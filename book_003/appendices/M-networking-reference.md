# Appendix M — Networking Reference

The socket interface, the constants, and the Ethernet, IPv4, TCP and UDP headers a systems programmer reads and writes by hand. Official sources: `man 7 socket`, `man 7 ip`, `man 7 tcp`, `man 7 udp`, `man 7 unix`, `man 7 epoll`; RFC 9293 *TCP* ([rfc9293.txt](../../reference/manuals/rfc/rfc9293.txt)) and RFC 768 *UDP* ([rfc768.txt](../../reference/manuals/rfc/rfc768.txt)); the IPv4 header is RFC 791 (not cached). The constants are evaluated by a C program (`samples/hdrconst.py`); the frame is built by `samples/mkpacket.py` with `struct` and then parsed by an independent implementation, `tshark`, which also validates the checksums (it reads the capture from standard input: on this machine it refuses to read capture files by name). Nothing here needs a privilege: capturing live traffic needs `CAP_NET_RAW`, which the test user does not have, so the tests build and read captures instead. Teaching chapters: [Chapter 13](../chapters/13-networking/README.md) (sockets, DNS, an epoll server, framing), [Chapter 14](../chapters/14-interprocess-communication/README.md) (UNIX sockets); Book 2's [Chapter 25](../../book_002/chapters/25-reverse-engineering-network-protocols/README.md) takes protocols apart.

<!-- diagrams: 1 -->

## M.1 A server in nine calls

```text
   socket(AF_INET, SOCK_STREAM, 0) ──▶ setsockopt(SO_REUSEADDR) ──▶ bind(addr) ──▶ listen(backlog)
        ──▶ accept4(…, SOCK_NONBLOCK|SOCK_CLOEXEC) ──▶ read/recv … write/send ──▶ close
   client:  socket ──▶ connect (non-blocking: EINPROGRESS, then wait for writability and read SO_ERROR) ──▶ …
   many connections: set every fd non-blocking, epoll_create1 ──▶ epoll_ctl(ADD) ──▶ epoll_wait loop
```

<!-- run: python3 -I samples/hdrconst.py sys/socket.h netinet/in.h sys/epoll.h AF_INET AF_UNIX SOCK_STREAM SOCK_DGRAM IPPROTO_TCP IPPROTO_UDP SOL_SOCKET SO_REUSEADDR EPOLLIN EPOLLOUT EPOLLERR EPOLLHUP -->
```text
AF_INET 2
AF_UNIX 1
SOCK_STREAM 1
SOCK_DGRAM 2
IPPROTO_TCP 6
IPPROTO_UDP 17
SOL_SOCKET 1
SO_REUSEADDR 2
EPOLLIN 1
EPOLLOUT 4
EPOLLERR 8
EPOLLHUP 16
```

`sockaddr_in` is `{ family: u16, port: u16 (big-endian), addr: u32 (big-endian), zero: [8]u8 }`: the byte order of the network is *big-endian*, so the port 8080 is stored `1f 90`. In Zig 0.17.1 the raw form is `std.os.linux.sockaddr.in` and the calls return `usize` with `-errno` ([Appendix C](C-linux-system-call-reference.md)).

## M.2 One frame, built by hand and parsed by someone else

The program packs an Ethernet II header, an IPv4 header and a TCP SYN with `struct`, computes both checksums (the Internet checksum: ones'-complement sum of 16-bit words; TCP's covers a pseudo-header too) and writes a one-packet pcap:

<!-- run: python3 -I samples/mkpacket.py samples/out/frame.pcap -->
```text
ethernet header 14 bytes: dst 0, src 6, ethertype 12 (0x0800)
ipv4 header 20 bytes at 14: version/ihl 0x45, total length 40, ttl 64, protocol 6, checksum 0x66cd
tcp header 20 bytes at 34: ports 40000 -> 8080, seq 1000, flags 0x02 (SYN), window 65535
```

`tshark`, with checksum verification switched on, reads it back: Ethernet type, IP protocol, the two checksum verdicts (`1` = good, `0` = bad), the ports and the flags field.

<!-- run: sh -c 'tshark -o ip.check_checksum:TRUE -o tcp.check_checksum:TRUE -r - -T fields -e eth.type -e ip.proto -e ip.checksum.status -e tcp.checksum.status -e tcp.srcport -e tcp.dstport -e tcp.flags -E separator=, < samples/out/syn.pcap' -->
```text
0x0800,6,1,1,40000,8080,0x0002
```

The same file with its last byte changed (the TCP checksum no longer matches, the IP header checksum still does):

<!-- run: sh -c 'tshark -o ip.check_checksum:TRUE -o tcp.check_checksum:TRUE -r - -T fields -e ip.checksum.status -e tcp.checksum.status -E separator=, < samples/out/bad.pcap' -->
```text
1,0
```

## M.3 Header cheat sheet

| Header | Size | Fields (offsets inside the header, big-endian) |
|---|---|---|
| Ethernet II | 14 | destination MAC 0, source MAC 6, EtherType 12 (`0x0800` IPv4, `0x86dd` IPv6, `0x0806` ARP) |
| IPv4 | 20 (+options) | version/IHL 0, total length 2, identification 4, flags/fragment 6, TTL 8, protocol 9 (6 TCP, 17 UDP), checksum 10, source 12, destination 16 |
| TCP | 20 (+options) | source port 0, destination port 2, sequence 4, acknowledgement 8, data offset (high nibble of byte 12), flags 13 (`FIN`=0x01 `SYN`=0x02 `RST`=0x04 `PSH`=0x08 `ACK`=0x10), window 14, checksum 16 |
| UDP | 8 | source port 0, destination port 2, length 4, checksum 6 |

The offsets agree with the program's own output above; the flag bit values and the UDP row are *from the RFCs, not re-run here*.

## M.4 Habits that prevent bugs

| Habit | Why |
|---|---|
| frame messages (length prefix) | TCP is a byte stream: one `send` is not one `recv` ([Chapter 13](../chapters/13-networking/README.md)) |
| handle `EINTR`, `EAGAIN`, short reads and writes | all normal |
| close on the side that is done; beware a reset destroying unread data | a server that closes while the client is still sending can lose the reply (seen in Book 2's Chapter 36) |
| `SO_REUSEADDR` on listeners in tests | quick restarts |
| tests use `127.0.0.1` and fixed, documented ports, and clean up servers with a `trap` | two copies of a test must not overlap |
