# Chapter 13 — Networking

<!-- diagrams: 6 -->

**Prerequisites:** [Book 1, Chapter 21](../../../book_001/chapters/21-files/README.md) (file descriptors, `read` and `write`), [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugging by experiment), [Book 2, Chapter 9](../../../book_002/chapters/09-dynamic-analysis-with-gdb/README.md) and [Chapter 14](../../../book_002/chapters/14-system-and-library-interfaces/README.md) (`strace`, system calls seen from outside), [Book 2, Chapter 25](../../../book_002/chapters/25-reverse-engineering-network-protocols/README.md) (protocols read off the wire). Book 3, Chapters 2 to 4 (the operating-system interface, Zig, the workshop) are assumed: this chapter uses Zig 0.17.1 and builds with `zig build`.

**By the end of this chapter you can:**
- Say what the kernel gives a program for networking and which system calls reach it, and call them from Zig without a C library.
- Lay out a socket address byte by byte and explain network byte order.
- Write a blocking TCP server, and read its system calls with `strace`.
- Explain why TCP is a byte stream and UDP is a sequence of datagrams, and show it.
- Build and parse a DNS query and answer, and say what a resolver does when the server is silent, absent or says no.
- Provoke the common network errors on purpose and handle each of them.
- Write a non-blocking server around `epoll`, including partial writes and back-pressure, and a client that cannot deadlock.
- Frame messages on a stream, so that a message split across reads, or two messages in one read, are both handled.
- Test a network server against a model with random, randomly chunked sessions.

You will build **`znet`**, a small network utility (interfaces, port probe, TCP client, `epoll` echo server, DNS client, ping, framed-protocol client), and three servers that test it. Everything runs on `127.0.0.1`: no network access and no privileges are needed.

## 13.1 What the kernel gives a program

A program does not talk to a network card. It asks the kernel for a **socket**, a file descriptor that stands for one end of a conversation, and then it reads and writes it. Everything below the socket (TCP's retransmission, IP's routing, the driver, the card) is the kernel's business.

```text
   your program     znet, a web server, a database client
        |  socket(), bind(), connect(), read(), write() ... (system calls)
 ───────┼──────────────────────────────────────────────────────  user / kernel boundary
        v
   socket layer     a file descriptor, a send buffer, a receive buffer
        |
        v
   TCP | UDP | ICMP    ordering, retransmission, ports      (transport)
        |
        v
   IP                   addresses, routing, fragmentation     (network)
        |
        v
   device driver  ->  network card, or the loopback device "lo" (a software interface)
```

The interfaces the kernel knows are listed in `/proc/net/dev`, and two `ioctl` calls on any socket give an interface's IPv4 address and its MTU (the largest packet it sends). `znet ifaces` does that. Which interfaces your machine has is your machine's business, so the chapter pins only the one every Linux machine has, the **loopback** interface `lo`:

<!-- run: ./demos/ifaces.sh -->
```text
$ ./demos/ifaces.sh
lo 127.0.0.1 mtu 65536
```

`lo` is a software interface: whatever a program sends to `127.0.0.1` comes straight back up the stack on the same machine. That is why every lab in this chapter is reproducible, and why none of them needs a second computer. It is also a limit: loopback never loses, reorders or delays packets, so it cannot show those failures. Say so whenever a test passes here and might not pass across a real network.

> **Look it up.** `man 7 socket`, `man 7 ip`, `man 7 tcp`, `man 7 udp` describe what Linux implements. RFC 9293 (TCP, cached as [`rfc9293.txt`](../../../reference/manuals/rfc/rfc9293.txt)) and RFC 768 (UDP, [`rfc768.txt`](../../../reference/manuals/rfc/rfc768.txt)) describe the protocols themselves.

## 13.2 Calling the kernel from Zig

Zig 0.17.1 has a layer of wrappers for the Linux system calls, `std.os.linux`. They return a plain `usize`: either the result, or the negative of an error number (`-errno`) cast to unsigned. Nothing is thrown. You must look. The first thing in `src/sys.zig` is the function that does the looking:

<!-- listing: src/sys.zig:23-40 -->
```zig
pub fn check(rc: usize) Error!usize {
    const e = linux.errno(rc);
    if (e == .SUCCESS) return rc;
    last_errno = e;
    return switch (e) {
        .AGAIN => error.WouldBlock,
        .INTR => error.Interrupted,
        .CONNREFUSED => error.ConnectionRefused,
        .CONNRESET => error.ConnectionReset,
        .PIPE => error.BrokenPipe,
        .ADDRINUSE => error.AddressInUse,
        .TIMEDOUT => error.TimedOut,
        .PERM, .ACCES => error.PermissionDenied,
        .NOENT => error.NotFound,
        .INVAL => error.Invalid,
        else => error.Unexpected,
    };
}
```

`linux.errno` turns the raw value into an `E` enum (`.CONNREFUSED`, `.AGAIN`, ...); `check` keeps the number in `last_errno` for messages and returns a small Zig error set the callers can `switch` on. A project would give every errno its own error; this book maps the ones it uses, and everything else is `Unexpected`.

`src/net.zig` builds sockets on top. These are the whole TCP server setup and client setup:

<!-- listing: src/net.zig:43-50 -->
```zig
pub fn listen(port: u16, backlog: u32) !i32 {
    const fd = try socket(linux.SOCK.STREAM);
    errdefer sys.close(fd);
    try setReuse(fd);
    try bind(fd, &addr(.{ 127, 0, 0, 1 }, port));
    _ = try sys.check(linux.listen(fd, backlog));
    return fd;
}
```

<!-- listing: src/net.zig:52-57 -->
```zig
pub fn dial(ip: Ip4, port: u16) !i32 {
    const fd = try socket(linux.SOCK.STREAM);
    errdefer sys.close(fd);
    try connect(fd, &addr(ip, port));
    return fd;
}
```

(`errdefer` closes the descriptor if a later step fails: without it, every failed `bind` would leak a file descriptor.)

Two facts about Zig 0.17.1 that cost me time and are worth knowing. The standard library's `main` can take a `std.process.Init` (that is how these programs read their arguments: `init.minimal.args.iterate()`); and the old array-repetition form `[_]T{.{}} ** n` is rejected in a declaration ("binary operator '*' has whitespace on one side"), where `@splat(.{})` works. Verify such things against the compiler you have: the language and the standard library changed a lot between releases.

## 13.3 Addresses

An IPv4 socket address is a 16-byte structure, `sockaddr_in`: a 2-byte family, a 2-byte port, a 4-byte address, 8 bytes of padding. Port and address are in **network byte order**: big-endian, most significant byte first, whatever the processor does.

```text
 offset  0     1     2     3     4     5     6     7     8 .. 15
       +-----+-----+-----+-----+-----+-----+-----+-----+-------------+
       | family    |   port    |       IPv4 address    |   zero pad  |
       | 02    00  | 4c    2c  | 7f   00    00    01   | 00 x 8      |
       +-----+-----+-----+-----+-----+-----+-----+-----+-------------+
          AF_INET     19500        127 . 0 . 0 . 1
        (little-endian,          (big-endian: network byte order)
         host order)
```

The family is a host-order `u16` (2, `AF_INET`, stored little-endian on x86-64: `02 00`). The port 19500 is `0x4c2c`, stored `4c 2c`. The program `addr` builds the structure with `net.addr` and prints the bytes the kernel receives:

<!-- run: ./zig-out/bin/addr 127.0.0.1:19500 -->
```text
$ ./zig-out/bin/addr 127.0.0.1:19500
sizeof 16
02 00 4c 2c 7f 00 00 01 00 00 00 00 00 00 00 00
```

<!-- expect: ./zig-out/bin/addr 127.0.0.1:19500 => 4c 2c -->
The bytes `4c 2c` are the port, high byte first; a program that forgot `nativeToBig` would send `2c 4c`, port 11340, and `connect` would go to the wrong port without any error. The function is short:

<!-- listing: src/net.zig:9-11 -->
```zig
pub fn addr(ip: Ip4, port: u16) Addr {
    return .{ .port = std.mem.nativeToBig(u16, port), .addr = @bitCast(ip) };
}
```

and a unit test in the same file (`zig build test`) pins the first eight bytes, so the byte order is checked on every build.

## 13.4 A blocking server

The simplest server calls four system calls in order: `socket`, `bind`, `listen`, `accept4`, and then reads and writes the connection until the client closes. `echo1` does exactly that, one client at a time:

<!-- listing: src/echo1.zig:7-28 -->
```zig
pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const port = std.fmt.parseInt(u16, args.next() orelse "19501", 10) catch 19501;
    const once = if (args.next()) |a| std.mem.eql(u8, a, "--once") else false;
    const lfd = try net.listen(port, 16);
    sys.print("echo1 listening on 127.0.0.1:{d}\n", .{port});
    while (true) {
        const cfd: i32 = @intCast(try sys.check(linux.accept4(lfd, null, null, linux.SOCK.CLOEXEC)));
        var total: usize = 0;
        var buf: [4096]u8 = undefined;
        while (true) {
            const n = net.recv(cfd, &buf) catch break;
            if (n == 0) break; // the peer closed its side
            net.sendAll(cfd, buf[0..n]) catch break;
            total += n;
        }
        sys.close(cfd);
        sys.print("served a client, echoed {d} bytes\n", .{total});
        if (once) return;
    }
}
```

Run it with a client, under `strace`, and the program's whole conversation with the kernel is visible (the demo restricts the trace to the network calls, so start-up noise is out of the way):

<!-- run: ./demos/strace_echo.sh -->
```text
$ ./demos/strace_echo.sh
socket(AF_INET, SOCK_STREAM|SOCK_CLOEXEC, IPPROTO_IP) = 3
setsockopt(3, SOL_SOCKET, SO_REUSEADDR, [1], 4) = 0
bind(3, {sa_family=AF_INET, sin_port=htons(19501), sin_addr=inet_addr("127.0.0.1")}, 16) = 0
listen(3, 16)                           = 0
accept4(3, NULL, NULL, SOCK_CLOEXEC)    = 4
recvfrom(4, "hello", 4096, 0, NULL, NULL) = 5
sendto(4, "hello", 5, MSG_NOSIGNAL, NULL, 0) = 5
recvfrom(4, "", 4096, 0, NULL, NULL)    = 0
close(4)                                = 0
```

Read it as a story. `socket` returns descriptor 3, a socket that is not yet anything. `setsockopt SO_REUSEADDR` lets the program bind a port that is still in the `TIME_WAIT` state from a previous run (without it, restarting a server often fails with `EADDRINUSE` for a minute). `bind` gives it a local address. `listen` turns it into a **listening socket**: the kernel now completes connection handshakes on its behalf and queues them (the 16 is the length of that queue, the *backlog*). `accept4` takes the next completed connection off the queue and returns a **new** descriptor, 4: the listening socket stays what it was.

```text
   listening socket (fd 3)               connected socket (fd 4)
   ┌──────────────────────┐              ┌──────────────────────┐
   │ 127.0.0.1:19501      │   accept4    │ 127.0.0.1:19501      │
   │ state LISTEN         │ ───────────> │ <-> 127.0.0.1:54321  │
   │ queue of handshakes  │              │ send + receive buffer│
   └──────────────────────┘              └──────────────────────┘
        one per server                       one per client
```

The connected socket is identified by four numbers: local address and port, remote address and port. That is why a server on one port can serve thousands of clients. The last `recvfrom` returned 0: **end of stream**, the client closed its side. A `read` of zero bytes on a stream means "no more, ever", and every server loop must treat it as the end, not as an error and not as "nothing yet".

The limit of `echo1` is plain: while it is inside `recv` for one client, a second client waits in the queue. Sections 13.8 onward fix that.

## 13.5 A stream and a datagram

The two transport protocols differ in what a `recv` means. `boundaries` sends three 2-byte messages over TCP and three over UDP, both over loopback and inside one process, and reads them back:

<!-- run: ./zig-out/bin/boundaries -->
```text
$ ./zig-out/bin/boundaries
tcp: 3 sends of 2 bytes, 1 recv got 6 bytes: abcdef
udp: recv 1 got 2 bytes: ab
udp: recv 2 got 2 bytes: cd
udp: recv 3 got 2 bytes: ef
udp: 3-byte datagram, 1-byte buffer: got 1 byte: x; more to read: false
```

TCP delivers a **byte stream**: three `send`s of two bytes arrived as one `recv` of six, because the kernel is free to join them and to cut them anywhere. UDP preserves **datagram boundaries**: each `recv` returns exactly one datagram. A datagram larger than your buffer is cut, and the rest is lost: the 3-byte datagram read with a 1-byte buffer gave one byte and nothing more to read.

Two honest notes. First, the TCP line depends on `TCP_NODELAY`. Without it, Nagle's algorithm (RFC 9293 section 3.7.4 describes it) may hold the second and third small segments back until the first is acknowledged, and `recv` could return two bytes; the program switches Nagle off and waits (with the `FIONREAD` ioctl, which reports how many bytes are queued) so the output is the same every time. Second, on loopback the stream almost never splits a message; across a real network it will. **Code that reads a stream must never assume that one `send` equals one `recv`.** Section 13.9 is about that.

## 13.6 DNS

Programs usually name machines, not addresses. The **Domain Name System** turns `example.test` into `10.1.2.3`. A C program calls `getaddrinfo`, which reads `/etc/nsswitch.conf`, `/etc/hosts` and `/etc/resolv.conf`, may load plug-in libraries and may talk to a local caching service. A Zig program built without libc has none of that, so the honest way to learn what a resolver does is to write the DNS part yourself. The protocol is small: one UDP datagram out, one back.

```text
 DNS message (RFC 1035)                       a query for "example.test", type A, class IN
 ┌────────────────────────────────────┐
 │ id (2) | flags (2) | qdcount (2)   │      12 34 | 01 00 | 00 01
 │ ancount (2) | nscount (2) | arcount│      00 00 | 00 00 | 00 00
 ├────────────────────────────────────┤
 │ question: name | type (2) | class  │      07 "example" 04 "test" 00 | 00 01 | 00 01
 ├────────────────────────────────────┤
 │ answers: name | type | class | ttl │      c0 0c  (a pointer: "the name at offset 12")
 │          rdlength | rdata          │      00 01 | 00 01 | 00 00 00 3c | 00 04 | 0a 01 02 03
 └────────────────────────────────────┘
 a name is length-prefixed labels ending in 00; a byte pair starting with the bits 11 points back into the message
```

The query builder and the answer parser are the same size as the picture:

<!-- listing: src/dns.zig:9-19 -->
```zig
pub fn buildQuery(out: []u8, id: u16, name: []const u8) !usize {
    std.mem.writeInt(u16, out[0..2], id, .big);
    std.mem.writeInt(u16, out[2..4], 0x0100, .big); // recursion desired
    std.mem.writeInt(u16, out[4..6], 1, .big); // one question
    @memset(out[6..12], 0);
    var i: usize = 12;
    i += try writeName(out[i..], name);
    std.mem.writeInt(u16, out[i..][0..2], 1, .big); // type A
    std.mem.writeInt(u16, out[i + 2 ..][0..2], 1, .big); // class IN
    return i + 4;
}
```

<!-- listing: src/dns.zig:47-77 -->
```zig
pub fn parseReply(msg: []const u8) !Reply {
    if (msg.len < 12) return error.Truncated;
    var r: Reply = .{
        .id = std.mem.readInt(u16, msg[0..2], .big),
        .rcode = @intCast(std.mem.readInt(u16, msg[2..4], .big) & 0xf),
        .answers = undefined,
        .count = 0,
    };
    const qd = std.mem.readInt(u16, msg[4..6], .big);
    const an = std.mem.readInt(u16, msg[6..8], .big);
    var pos: usize = 12;
    for (0..qd) |_| {
        pos = try skipName(msg, pos);
        pos += 4;
    }
    for (0..an) |_| {
        pos = try skipName(msg, pos);
        if (pos + 10 > msg.len) return error.Truncated;
        const rtype = std.mem.readInt(u16, msg[pos..][0..2], .big);
        const ttl = std.mem.readInt(u32, msg[pos + 4 ..][0..4], .big);
        const rdlen = std.mem.readInt(u16, msg[pos + 8 ..][0..2], .big);
        pos += 10;
        if (pos + rdlen > msg.len) return error.Truncated;
        if (rtype == 1 and rdlen == 4 and r.count < r.answers.len) {
            r.answers[r.count] = .{ .ip = msg[pos..][0..4].*, .ttl = ttl };
            r.count += 1;
        }
        pos += rdlen;
    }
    return r;
}
```

(The parser reads at most eight A records and rejects anything that runs past the end of the message: a datagram off the network is *input*, and every length in it must be checked before it is used. Chapter 26 of this book returns to that; for now note the two `Truncated` returns.)

For the lab, `dnsd` is a tiny authoritative server that knows two names, `example.test` (10.1.2.3, ttl 60) and `mail.example.test` (10.1.2.4, ttl 300), and says `NXDOMAIN` (rcode 3) for everything else. The demo asks it with `znet dns`, then asks the same question with `dig`, the standard tool, which proves that the bytes we build are really DNS, and then asks a server that never answers and an address where there is no server:

<!-- run: ./demos/dns.sh -->
```text
$ ./demos/dns.sh
example.test A 10.1.2.3 ttl 60
mail.example.test A 10.1.2.4 ttl 300
znet: nope.test: rcode 3 (NXDOMAIN)
10.1.2.3
znet: no reply within 500 ms
znet: recv: ConnectionRefused (CONNREFUSED)
```

Four outcomes, four different meanings, and a program must tell them apart:

| What happened | What the program sees |
|---|---|
| the server answers | a reply with rcode 0 and answer records |
| the server answers "no such name" | a reply with rcode 3 (`NXDOMAIN`): **a result**, do not retry |
| the server is there but silent | nothing: only a timeout tells you (here 500 ms, `poll`) |
| nothing listens on that port | the kernel gets an ICMP "port unreachable" and, because `znet dns` called `connect` on the UDP socket, the next `recv` fails with `ECONNREFUSED` |

The last row is a good trick: `connect` on a datagram socket sends nothing. It only fixes the peer, and in exchange the kernel reports that peer's ICMP errors to you.

> **Look it up.** RFC 1035 defines the message format; it is **not** among the cached manuals and I did not fetch it for this chapter, so the layout above is checked by experiment instead: `dig` accepts our query and our parser reads `dig`'s view of the answers (the ttl 300 above is what `dig` also sees). `man 5 resolv.conf` and `man 5 nsswitch.conf` say what the C library does.

## 13.7 Errors

Networks fail in more ways than files do. `errors` provokes seven of them on loopback, on purpose, and prints what the kernel says:

<!-- run: ./zig-out/bin/errors -->
```text
$ ./zig-out/bin/errors
connect to a closed port: ConnectionRefused (CONNREFUSED)
bind to a port in use: AddressInUse (ADDRINUSE)
recv on an idle non-blocking socket: WouldBlock (AGAIN)
wait 50 ms for data: timeout
recv after the peer reset: ConnectionReset (CONNRESET)
first send after the peer closed: ok
second send after the peer closed: BrokenPipe (PIPE)
raw socket: PermissionDenied (PERM)
```

- **`ECONNREFUSED`**: nothing listens on that port (the client got a TCP reset). Not "the server is down" in general: this machine answered, and said no.
- **`EADDRINUSE`**: a second `bind` to a port that is in use.
- **`EAGAIN`** (Zig: `WouldBlock`): a non-blocking call that cannot finish now. Not a failure: try again when `poll` or `epoll` says so.
- **The timeout** is not an error code at all. `poll` returned zero; the program decides how long it is willing to wait. Every blocking network call without a timeout is a program that can hang forever.
- **`ECONNRESET`**: the peer sent a reset (here `SO_LINGER` with a zero timeout makes `close` send one). Data in flight is lost.
- **`EPIPE`**: writing to a connection the peer has closed. The first `send` after the close is accepted (the kernel does not know yet); the reset that comes back makes the second one fail. By default Linux also raises the signal `SIGPIPE`, which kills a program that has not asked otherwise. `net.send` passes `MSG_NOSIGNAL`, so the program gets the error code instead: a server must never die because one client went away.
- **`EPERM` on a raw socket**: opening a raw IP socket needs the capability `CAP_NET_RAW`, which an ordinary user does not have. The line above is for a normal user (the demo prints `skipped` when run as root). So `tcpdump`, a hand-made TCP, and `ping` implemented with raw sockets are out of reach here; the capture tools Book 2 used had to work around the same limit.

Raw sockets are not the only way to send ICMP, though. Linux offers **ping sockets**: a datagram socket with protocol ICMP that an unprivileged user may open if their group is in the range in `/proc/sys/net/ipv4/ping_group_range` (on this machine the range covers everybody). `znet ping` uses one:

<!-- expect: ./zig-out/bin/znet ping 127.0.0.1 => icmp type 0 code 0 seq 1 -->
<!-- run: ./zig-out/bin/znet ping 127.0.0.1 -->
```text
$ ./zig-out/bin/znet ping 127.0.0.1
reply from 127.0.0.1: icmp type 0 code 0 seq 1, 16 bytes
```

ICMP type 0 is an echo **reply**: the kernel answered our echo request (type 8). The program built the request, including the checksum, itself (`checksum` in `src/znet.zig`, with a unit test that a message with its checksum in place sums to zero).

## 13.8 Non-blocking I/O and event loops

`echo1` serves one client at a time because `recv` **blocks**. Three common fixes: a thread per connection (Chapter 5), a process per connection (Chapter 14), or one thread that never blocks on any single connection. The third is the **event loop**, and it is how most servers that hold many mostly-idle connections work.

Two changes make it possible. A **non-blocking** socket returns `EAGAIN` instead of waiting. And the program asks the kernel *which* descriptors are ready, with `poll` (a list passed in at every call) or `epoll` (a set kept in the kernel; you ask it for the ready ones):

```text
   epoll_create1()  ──> an epoll instance (a set of descriptors the kernel watches)
   epoll_ctl(ADD, listening fd, EPOLLIN)
   ┌──────────────────────────────────────────────────────────────┐
   │ loop:                                                        │
   │   n = epoll_wait(...)           blocks until something is ready
   │   for each ready fd:                                         │
   │       listening fd  -> accept4(NONBLOCK), epoll_ctl(ADD)     │
   │       a connection  -> recv until EAGAIN, send what we got,  │
   │                        if send is partial: remember the rest,│
   │                        epoll_ctl(MOD, EPOLLOUT)              │
   └──────────────────────────────────────────────────────────────┘
```

`znet serve` is such a loop. The part worth reading is how it treats a **partial write**. `send` on a non-blocking socket may take only some of the bytes (the kernel's send buffer is full because the peer reads slowly). The server must keep the rest and wait until the socket is writable again, and, while it waits, **stop reading** from that client: otherwise it would keep reading and buffering input without bound for a client that does not read its output. That refusal to read is **back-pressure**, and it travels back through TCP: the kernel's receive buffer fills, the window closes, and the client's own `send` begins to return `EAGAIN`.

<!-- listing: src/znet.zig:198-265 -->
```zig
fn serve(port: u16, max: u32) !void {
    var conns: [64]Echo = @splat(.{});
    const lfd = try net.listen(port, 64);
    try net.setNonblock(lfd);
    const ep: i32 = @intCast(try sys.check(linux.epoll_create1(linux.EPOLL.CLOEXEC)));
    var le: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = 64 } };
    _ = try sys.check(linux.epoll_ctl(ep, linux.EPOLL.CTL_ADD, lfd, &le));
    sys.print("listening on 127.0.0.1:{d}\n", .{port});
    var closed: u32 = 0;
    var events: [32]linux.epoll_event = undefined;
    while (max == 0 or closed < max) {
        const n = sys.check(linux.epoll_wait(ep, &events, events.len, -1)) catch continue;
        for (events[0..n]) |ev| {
            const idx = ev.data.u64;
            if (idx == 64) {
                const fd = sys.check(linux.accept4(lfd, null, null, linux.SOCK.NONBLOCK | linux.SOCK.CLOEXEC)) catch continue;
                const slot = for (&conns, 0..) |*c, i| {
                    if (c.fd < 0) break i;
                } else {
                    sys.close(@intCast(fd));
                    continue;
                };
                conns[slot] = .{ .fd = @intCast(fd) };
                var ce: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = slot } };
                _ = linux.epoll_ctl(ep, linux.EPOLL.CTL_ADD, @intCast(fd), &ce);
                continue;
            }
            const c = &conns[idx];
            var done = false;
            if (c.off < c.len) { // finish the pending write first
                if (net.send(c.fd, c.buf[c.off..c.len])) |w| c.off += w else |e| switch (e) {
                    error.WouldBlock => {},
                    else => done = true,
                }
            }
            if (!done and c.off == c.len) {
                c.off = 0;
                c.len = 0;
                if (net.recv(c.fd, &c.buf)) |got| {
                    if (got == 0) {
                        done = true;
                    } else {
                        c.len = got;
                        c.total += got;
                        if (net.send(c.fd, c.buf[0..got])) |w| c.off = w else |e| switch (e) {
                            error.WouldBlock => {},
                            else => done = true,
                        }
                    }
                } else |e| switch (e) {
                    error.WouldBlock => {},
                    else => done = true,
                }
            }
            if (done) {
                sys.print("closed, echoed {d} bytes\n", .{c.total});
                sys.close(c.fd);
                c.* = .{};
                closed += 1;
                continue;
            }
            // while a write is pending we stop reading (backpressure): wait for OUT only
            const want: u32 = if (c.off < c.len) linux.EPOLL.OUT else linux.EPOLL.IN;
            var ce: linux.epoll_event = .{ .events = want, .data = .{ .u64 = idx } };
            _ = linux.epoll_ctl(ep, linux.EPOLL.CTL_MOD, c.fd, &ce);
        }
    }
}
```

How much does the kernel buffer before `send` says `EAGAIN`? Exercise 4 measures it; on this machine, from one run, a peer that never reads let about 2.6 million bytes through. The number depends on the kernel's buffer settings and its auto-tuning (`man 7 tcp`: `tcp_wmem`, `tcp_rmem`), so it is not pinned.

Now the other end. A client that writes everything and then reads the echo **deadlocks** against a server with back-pressure: the client is blocked in `send` because the server stopped reading; the server stopped reading because it cannot finish writing to the client; the client is not reading. `znet tcp` therefore polls for both readability and writability and does whichever is possible:

<!-- listing: src/znet.zig:114-168 -->
```zig
fn exchange(fd: i32, text: ?[]const u8, total: usize) !void {
    try net.setNonblock(fd);
    var chunk: [16384]u8 = undefined;
    var chunk_len: usize = 0;
    var chunk_off: usize = 0;
    var sent: usize = 0; // bytes put into chunk so far
    var recvd: usize = 0;
    var bad: usize = 0;
    var shut = false;
    var shown: [4096]u8 = undefined;
    var rx: [16384]u8 = undefined;
    while (true) {
        var ev: i16 = linux.POLL.IN;
        if (chunk_off < chunk_len or sent < total) ev |= linux.POLL.OUT;
        var p = [1]linux.pollfd{.{ .fd = fd, .events = ev }};
        const n = try sys.check(linux.poll(&p, 1, 5000));
        if (n == 0) return error.TimedOut;
        if (p[0].revents & linux.POLL.OUT != 0) {
            if (chunk_off == chunk_len and sent < total) {
                chunk_len = @min(chunk.len, total - sent);
                for (0..chunk_len) |i| chunk[i] = if (text) |t| t[sent + i] else pattern(sent + i);
                chunk_off = 0;
                sent += chunk_len;
            }
            if (chunk_off < chunk_len) {
                if (net.send(fd, chunk[chunk_off..chunk_len])) |w| chunk_off += w else |e| switch (e) {
                    error.WouldBlock => {},
                    else => return e,
                }
            }
            if (sent == total and chunk_off == chunk_len and !shut) {
                _ = try sys.check(linux.shutdown(fd, linux.SHUT.WR));
                shut = true;
            }
        }
        if (p[0].revents & (linux.POLL.IN | linux.POLL.HUP) != 0) {
            const got = net.recv(fd, &rx) catch |e| switch (e) {
                error.WouldBlock => continue,
                else => return e,
            };
            if (got == 0) break;
            for (rx[0..got], 0..) |b, i| {
                const want = if (text) |t| (if (recvd + i < t.len) t[recvd + i] else 0) else pattern(recvd + i);
                if (b != want) bad += 1;
                if (recvd + i < shown.len) shown[recvd + i] = b;
            }
            recvd += got;
        }
    }
    if (text != null and total <= shown.len) {
        sys.print("{s}\n", .{shown[0..recvd]});
    } else {
        sys.print("sent {d} bytes, received {d} bytes, mismatches {d}\n", .{ total, recvd, bad });
    }
}
```

The demo starts the server, sends a short text, then **4 MiB** of generated bytes (far more than both socket buffers hold, so back-pressure really happens), checks every byte of the echo, and finally probes the port:

<!-- run: ./demos/echo.sh -->
```text
$ ./demos/echo.sh
hello
sent 4194304 bytes, received 4194304 bytes, mismatches 0
open
listening on 127.0.0.1:19502
closed, echoed 5 bytes
closed, echoed 4194304 bytes
closed, echoed 0 bytes
```

(`probe` connects and leaves: the server logs a connection that echoed nothing, which is why the third close line says 0 bytes.)

## 13.9 Framing

A stream has no messages. A protocol that wants messages must put them back: with a delimiter (a newline), with a length in front, or by a fixed size. **LPQ**, the lab protocol of this chapter, uses a length: two bytes big-endian, then that many payload bytes. In a request the first payload byte is a command (`E` echo, `U` upper-case, `S` sum of the bytes, `C` count of frames so far, `Q` quit), and in a reply it is a status (0 ok, 1 error).

```text
   bytes on the wire:   00 06 45 68 65 6c 6c 6f   00 04 55 61 62 63
                        └─len─┘└ 'E' "hello" ──┘   └─len─┘└'U' "abc"┘

   one recv might return:  00 06 45 68 65          (a frame cut in two)
                      or:  6c 6c 6f 00 04 55 61 62 63   (the rest, and the next frame, cut again)
   The Decoder collects bytes; next() returns a frame only when ALL of it has arrived.
```

The `Decoder` is the part that makes this work, and it is a good first piece of code for a systems programmer to test, because it is pure: no sockets involved.

<!-- listing: src/frame.zig:9-37 -->
```zig
pub const Decoder = struct {
    buf: [2 + max_payload]u8 = undefined,
    len: usize = 0,

    /// Append bytes (at most what fits). Returns how many were taken.
    pub fn feed(d: *Decoder, bytes: []const u8) usize {
        const n = @min(bytes.len, d.buf.len - d.len);
        @memcpy(d.buf[d.len..][0..n], bytes[0..n]);
        d.len += n;
        return n;
    }

    /// The payload of the next complete frame, or null; the slice is valid until `consume`.
    pub fn next(d: *Decoder) Error!?[]const u8 {
        if (d.len < 2) return null;
        const n = std.mem.readInt(u16, d.buf[0..2], .big);
        if (n > max_payload) return error.FrameTooLarge;
        if (d.len < 2 + n) return null;
        return d.buf[2..][0..n];
    }

    /// Drop the frame returned by `next`.
    pub fn consume(d: *Decoder) void {
        const n = std.mem.readInt(u16, d.buf[0..2], .big);
        const total = 2 + @as(usize, n);
        std.mem.copyForwards(u8, d.buf[0 .. d.len - total], d.buf[total..d.len]);
        d.len -= total;
    }
};
```

Its tests feed a frame one byte at a time (and check that no frame appears early), feed two frames in one chunk, and feed an oversize length (a 1025-byte frame is refused): `zig build test`. The limit is deliberate. A length field comes from the network, so it is **untrusted input**: without `max_payload` a peer could announce 65,535 bytes per frame on thousands of connections and use up memory.

`framed` is the server: the same `epoll` structure as `znet serve`, a `Decoder` per connection, replies queued in a buffer and flushed when the socket allows. The demo sends five frames in one write, then three frames dribbled one byte at a time (with a pause between bytes, so each byte really is its own segment), then a length of 1025 over a raw socket:

<!-- run: ./demos/frames.sh -->
```text
$ ./demos/frames.sh
-- one write, five frames
<- ok hi
<- ok ABC
<- ok 294
<- ok 4
<- error: unknown command
-- one byte at a time
<- ok hello
<- ok bye
-- length 1025
00000000: 0010 0166 7261 6d65 2074 6f6f 206c 6172  ...frame too lar
00000010: 6765                                     ge
-- server log
framed listening on 127.0.0.1:19503
closed after 5 frames
closed after 2 frames
closed after 0 frames
```

The `C` command answered 4: it counts *frames on this connection*, which shows the server keeps state per connection. The `Z` frame got an error reply and the connection continued: an unknown command is the client's mistake, not a reason to hang up. The length 1025 is different. The server cannot know where the next frame starts, so it answers once (status 1, `frame too large`) and closes: after a framing error, the stream cannot be trusted.

## 13.10 The utility, and how it is tested

`znet` has seven subcommands; every one is a section of this chapter:

| Command | What it does | Section |
|---|---|---|
| `znet ifaces` | interfaces, addresses, MTU | 13.1 |
| `znet probe HOST PORT` | `open`, `closed (ECONNREFUSED)` or `timeout` | 13.7 |
| `znet tcp HOST PORT TEXT` or `--bytes N` | non-blocking client, checks the echo | 13.8 |
| `znet serve PORT [--max N]` | `epoll` echo server | 13.8 |
| `znet dns SERVER:PORT NAME` | an A query | 13.6 |
| `znet ping IP` | one ICMP echo, unprivileged | 13.7 |
| `znet frame HOST PORT [--split] CMD TEXT ...` | LPQ client | 13.9 |

Network code is the code that most needs tests that do not trust the author. Three kinds are in `make test`:

1. **Unit tests** (`zig build test`) for everything that does not need a socket: the address layout, the errno mapping, the checksum, the frame `Decoder`, the DNS builder and parser, and `dnsd`'s answers.
2. **A random-session test** (`fuzz_framed.py`, port 19504): 200 random sessions (random commands, random binary arguments, random lengths up to 300), cut into random chunks of 1 to 4000 bytes, eight sessions at a time against the single-threaded server, compared reply by reply with a Python model of the protocol. One more session pipelines 600 frames of 1000 bytes without reading until it has sent everything, which forces the server's back-pressure path, and one sends the oversize length. **A control**: `make test` also runs the same script with a deliberately wrong model (`FUZZ_BREAK=1`, the `C` command off by one) and requires it to *fail*. A test that cannot fail proves nothing.
3. **The prose check**: every output in this chapter is produced by the demo scripts and compared with the text.

What the tests do not cover: loss, reordering, slow links, half-open connections after a crash, IPv6, and anything that needs a second machine. Loopback is a friendly network; say so in your own test reports.

## 13.11 Guided exercises

1. **Addresses by hand.** Without running anything, write the 16 bytes of the `sockaddr_in` for `192.168.1.20:8080`. Check with `addr`.
2. **A UDP echo.** Write a UDP echo server and a client that sends each of its arguments as a separate datagram and prints each echo. The server must reply to *whoever sent* the datagram (a UDP socket has no connection).
3. **DNS on the wire.** Send the query for `mail.example.test` to `dnsd` from a script of your own (Python is fine), print the response in hex and find, by hand, the bytes of the ttl and of the IPv4 address.
4. **How much buffer?** Write a program that connects to a listener that never reads, switches its socket to non-blocking and sends until `EAGAIN`. Report the number of bytes, and say why the number is not a constant of nature.
5. **A new command.** Add a command `R` (reverse the argument) to `framed` as a patch, and test it with `znet frame`.

## 13.12 Independent challenge

**A relay.** Write `relay LISTEN_PORT TARGET_PORT`, a TCP forwarder on `127.0.0.1` built on `epoll`: each client connection gets its own connection to the target, and bytes are copied both ways. It must handle partial writes, must apply back-pressure per direction (one direction stalling must not stop the other), and must pass an end-of-file on as `shutdown(SHUT_WR)` once the data before it has been written, so that a client which has finished sending can still read the rest. Test it by putting it between `znet tcp --bytes 3000000` and `znet serve`.

## 13.13 Documentation exercise

`man 2 recv` describes the flag `MSG_TRUNC`. Find what it does for an Internet datagram socket, predict what the 1-byte-buffer read of section 13.5 returns when you pass it, and verify it with a program.

## 13.14 Summary and what to carry forward

- A socket is a file descriptor; the calls are `socket`, `bind`, `listen`, `accept4`, `connect`, `send`, `recv`, `shutdown`, `close`. On Zig 0.17.1 they are in `std.os.linux`, return `usize`, and report an error as `-errno`: **look at every result**.
- Addresses are structures with fixed layouts and **network byte order**. One wrong byte order is a silent wrong destination.
- TCP is a byte stream (no message boundaries), UDP a datagram service (boundaries kept, size limited, no delivery promise). A zero-byte `recv` on a stream is end of stream.
- Every length and every field that comes off the wire is untrusted: check before using.
- There are four kinds of failure, and they need four kinds of handling: refused, reset, silent, and slow. A timeout is something the program decides, not something the kernel reports.
- A non-blocking server needs an event loop (`epoll`), must handle partial writes, and must stop reading when it cannot write (back-pressure). A client that writes everything before it reads can deadlock.
- Reusable components in this chapter's `src/`: `sys.zig` (errno), `net.zig` (sockets), `frame.zig` (framing), `dns.zig`. Chapter 14 reuses `sys.zig`; Chapter 15's supervisor reuses the `epoll` structure and the framing for its control socket; Project 1 (the utility suite) and Project 2 (the supervisor) build on both.

Next: Chapter 14, the other ways two programs on one machine talk to each other.
