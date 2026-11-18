# Chapter 24 — Reverse Engineering Network Protocols

<!-- diagrams: 5 -->

**Prerequisites:** Book 2, Chapters 8 (dynamic analysis with GDB), 13 (system and library interfaces: sockets, `strace`, the recording proxy) and 23 (binary file formats: fields, endianness, checksums, specifications); from Book 1, [your first executable and its system calls](../../../book_001/chapters/02-first-executable/README.md) (Chapter 2) and [debugging](../../../book_001/chapters/22-debugging/README.md) (Chapter 22).

**By the end of this chapter you can:**
- Say what TCP and UDP give a program (a byte stream, a datagram) and what they do not (message boundaries, for TCP), and show it from the system calls.
- Capture a conversation between two programs on one machine, without privileges, and read it as bytes.
- Recover a protocol's **frame**: type, sequence number, length, payload, checksum, from captures, by forming hypotheses and testing them on every frame.
- Recover its **state machine** and its **error behavior** by sending it things a normal client never sends.
- Write the protocol as a **specification**, build a client and a server from it that have never seen the original code, and show they interoperate **byte for byte**.
- Recognize the two classic framings (length prefix, delimiter) in a real protocol, HTTP, as curl speaks it.

A file (Chapter 23) holds its structure still while you study it. A protocol keeps it in *time*: who speaks first, what each message is answered with, what is remembered between messages. The method is Chapter 23's (observe, hypothesize, vary one thing, verify with a program) with two additions: you can *talk back* to the other side, and a mistake can break the conversation.

**A rule for this chapter, and the book.** Everything here runs on `127.0.0.1`, between programs we wrote. Sending crafted or unexpected messages to a service you do not own, or are not authorized to test, can be illegal and can damage it; Chapter 31 comes back to this. What you learn here is how to understand a protocol of your own, or one you have permission to study.

## 24.1 The method

```text
      client  ------------>  recording proxy  ------------>  server
     (the one you          (logs every byte and            (the one you
      can drive)            its direction)                  can run)
                                  |
                                  v
        1 capture a session  ->  2 find frames and fields  ->  3 vary one thing, capture again
                  ^                                                       |
                  |                                                       v
        6 test an independent   <-  5 write the specification   <-  4 hypothesis fails? back to 2
          client and server                                          hypothesis holds on EVERY frame?
```

Without the original program you only get step 1 from someone else's capture. With it, you get the strongest tool in this chapter: **change the input and look at the output**, as in Chapter 23, and a second one: send what the client never would. Both are available here, because the lab has a server and a client.

## 24.2 What the network gives a program

Two transports matter. Their difference is the first thing to establish about any protocol, because it decides how messages must be framed:

```text
   TCP (SOCK_STREAM)                                   UDP (SOCK_DGRAM)
   a connection, then one endless byte stream          no connection; independent datagrams

   sender writes:   [AAAA] [BBBBBB] [CC]               sender sends:    [AAAA] [BBBBBB] [CC]
   receiver reads:  [AAAAB] [BBBBBCC]   (any cut)      receiver gets:   [AAAA] [BBBBBB] [CC]  (or fewer; any order)

   reliable and in order; boundaries NOT kept          boundaries kept; nothing is guaranteed
```

`man 7 tcp` says it in one sentence: *"It provides a reliable, stream-oriented, full-duplex connection ... TCP does not preserve record boundaries."* And `man 7 udp`: *"It implements a connectionless, unreliable datagram packet service."* Consequence: **a protocol over TCP has to carry its own message boundaries** (a length in front, or a delimiter), while a protocol over UDP gets them from the network but has to cope with loss, duplicates and reordering.

## 24.3 Capturing, on one machine, without privileges

The usual tools are **Wireshark** (a GUI) and **`tcpdump`**/**`tshark`** (command line); they read packets from a network interface. Capturing needs a privilege, and on the loopback interface, where both our programs live, an ordinary account on this machine does not have it (Chapter 13). I did not run the Wireshark GUI for this chapter. What I ran is the same information obtained another way: a **recording proxy** between the client and the server (`../13-system-and-library-interfaces/recproxy.py`, introduced in Chapter 13) logs each message and its direction, and `mkpcap.py` writes that log as a capture file that `tshark` can read. The result is a **reconstruction, not a recording** (no real timing or retransmission); it does show what the *streams* carried.

## 24.4 The lab, and a first session

`make` builds three stripped programs: **`out/kvd`**, a server (TCP and UDP on a port you give it; it serves one TCP session, then exits), **`out/kvc`**, a client (`kvc PORT COMMAND...`, each command one argument: `set KEY VALUE`, `get KEY`, `del KEY`, `list`), and `out/kvd2` (the challenge). The sources (`samples/kvd.c`, `samples/kvc.c`) are the answer key: do not read them before §24.11. `kvsession.sh` starts the server, a proxy, and a client, and cleans up.

The client's own output, for three commands:

<!-- run: ./demos.sh capture -->
```text
$ ./demos.sh capture
session 00001000, max value 64
ok
value: blue
keys 1: color
```

It says `session 00001000, max value 64` before it has been asked anything: the server told it. Now the same session as the proxy saw it, one line per message (the proxy joins consecutive chunks in the same direction, because how TCP cut the stream is not meaning):

<!-- run: ./demos.sh capture_raw -->
```text
$ ./demos.sh capture_raw
C>S 12 b'\x01\x01\x00\x07KVP\x01kvc?'
S>C 11 b'\x81\x01\x00\x06\x00\x00\x10\x00\x00@\xd8'
C>S 15 b'\x02\x02\x00\n\x05colorblue\xda'
S>C 5 b'\x80\x02\x00\x00\x82'
C>S 10 b'\x03\x03\x00\x05color*'
S>C 9 b'\x82\x03\x00\x04blue1'
C>S 5 b'\x05\x04\x00\x00\t'
S>C 13 b'\x84\x04\x00\x08\x00\x01\x05color\xb5'
C>S 5 b'\x0f\x05\x00\x00\x14'
S>C 5 b'\x80\x05\x00\x00\x85'
```

Ten messages, five requests and five answers, strictly alternating: the client never sends a second request before the answer to the first (a **request-response** protocol; the alternation is also why the proxy's log lines are clean). Read as hex, which is what you stare at:

<!-- run: ./demos.sh capture_hex -->
```text
$ ./demos.sh capture_hex
> 01 01 00 07 4b 56 50 01 6b 76 63 3f
< 81 01 00 06 00 00 10 00 00 40 d8
> 02 02 00 0a 05 63 6f 6c 6f 72 62 6c 75 65 da
< 80 02 00 00 82
> 03 03 00 05 63 6f 6c 6f 72 2a
< 82 03 00 04 62 6c 75 65 31
> 05 04 00 00 09
< 84 04 00 08 00 01 05 63 6f 6c 6f 72 b5
> 0f 05 00 00 14
< 80 05 00 00 85
```

### Hypotheses, one at a time

Look only at the bytes, and write each hypothesis down with the evidence that would kill it:

1. **Direction decides the first byte.** Client messages begin with `01`, `02`, `03`, `05`, `0f`; server messages with `81`, `80`, `82`, `84`. The client's values are small, the server's all have the high bit set: a **type**, with the high bit marking "response". (Kill it: a client message that starts with a byte ≥ `80`. None here. Hypothesis.)
2. **The second byte counts requests.** `01 02 03 04 05` in the client's messages; each answer repeats its request's number: a **sequence number**, echoed. (Kill it: a session where the numbers do not go up by one. Chapter exercise 3 asks what the server does with them.)
3. **Bytes 2 and 3 are a length.** `00 07`, then 7 bytes of payload; `00 0a`, 10; `00 00`, no payload. In every message, `4 + length + 1` is the message's size: 12 = 4 + 7 + 1, 15 = 4 + 10 + 1, 5 = 4 + 0 + 1. Big endian: a little-endian reading of `00 07` would be 1792, and no message is that long (Chapter 23's small-number test).
4. **The last byte is a checksum.** It changes with the content and is the only byte that is not obviously text or a count. Which function? `trailer.py` tests three simple candidates on every frame:

<!-- run: ./demos.sh capture_trailer -->
```text
$ ./demos.sh capture_trailer
10 frames
  sum mod 256        matches 10 of 10
  xor of the bytes   matches 2 of 10
  (-sum) mod 256     matches 0 of 10
```

The **sum of the other bytes, modulo 256**, matches all ten. The exclusive-or of the bytes matches a few (two of ten here): a wrong hypothesis that is right sometimes is exactly why you test **every** frame, not the first one. (The same test on 20 frames from a longer session, in `check_chapter.py`, gives 20 of 20 for the sum.)

5. **The payloads.** `HELLO` carries `4b 56 50 01 6b 76 63`: `KVP`, a `01`, `kvc`: a magic, a version, the client's name. `SET` carries `05 63 6f 6c 6f 72 62 6c 75 65`: a length byte, `color`, then `blue`: **a key with its length in front, then the value running to the end of the frame**. `GET` carries just `color` (the whole payload is the key); `LISTING` carries `00 01` (a count: **big endian** again), then `05 color`.

```text
   one frame (both directions)
   +------+------+-----------------+-----------------------------+----------+
   | type | seq  | length          | payload                     | check    |
   | u8   | u8   | u16 big endian  | `length` bytes              | u8       |
   +------+------+-----------------+-----------------------------+----------+
   offset 0      1      2..3           4 .. 4+length-1               4+length

   check = (sum of every byte before it) mod 256
   SET payload:  | klen u8 | key (klen bytes) | value (rest of the payload) |
```

`kvp.py` turns the log into words, using the hypotheses above as code. If it ever fails (a bad checksum, a frame that runs past the end of a message) a hypothesis was wrong:

<!-- run: ./demos.sh capture_decoded -->
```text
$ ./demos.sh capture_decoded
C>S seq  1  HELLO: magic 'KVP', version 1, name 'kvc'
S>C seq  1  WELCOME: session 0x00001000, max value 64
C>S seq  2  SET: key 'color', value 'blue'
S>C seq  2  OK
C>S seq  3  GET: key 'color'
S>C seq  3  VALUE: 'blue'
C>S seq  4  LIST
S>C seq  4  LISTING: 1 keys ['color']
C>S seq  5  BYE
S>C seq  5  OK
```

## 24.5 What `tshark` shows

The same capture as a packet analyzer shows it, from the reconstructed capture file (frames 1 to 3 are the TCP handshake and the even frames are acknowledgements, so I show only the frames that carry data):

<!-- run: ./demos.sh capture_tshark -->
```text
$ ./demos.sh capture_tshark
4 40000 18402 12
6 18402 40000 11
8 40000 18402 15
10 18402 40000 5
12 40000 18402 10
14 18402 40000 9
16 40000 18402 5
18 18402 40000 13
20 40000 18402 5
22 18402 40000 5
```

`tshark` knows TCP but not our protocol, so it shows the *transport*: the client's port (40000 is made up by `mkpcap.py`; a real capture would show the kernel's choice), the server's, and how many bytes each segment carried (12, 11, 15, 5, ... the sizes of the messages above). The payload of frame 4 is the first request:

<!-- run: ./demos.sh capture_tshark_payload -->
```text
$ ./demos.sh capture_tshark_payload
010100074b5650016b76633f
```

(The bytes `010100074b5650016b76633f` are the HELLO of the hex dump.) Wireshark can be taught a new protocol with a *dissector* (written in Lua) that does what `kvp.py decode` does; I did not write one for this chapter.

## 24.6 State, errors, and what a normal client never sends

A capture shows what a client *does*. The rules of a protocol are in what the server does with what a client *doesn't*. So talk to it. `probe.py SERVER PROBE` starts a fresh server, sends hand-made bytes, and prints the answers decoded. Four experiments:

<!-- run: python3 probe.py ./out/kvd hello-first -->
```text
$ python3 probe.py ./out/kvd hello-first
seq 1: ERROR: code 4, 'hello first'
```

A request before `HELLO`: **ERROR, code 4**, text `hello first`. So there is a **state**: the session starts unauthenticated-ish and `HELLO` moves it forward (`BYE` is allowed in either state: the probe `bye-first` shows that).

<!-- run: python3 probe.py ./out/kvd bad-checksum -->
```text
$ python3 probe.py ./out/kvd bad-checksum
seq 1: WELCOME: session 0x00001000, max value 64
seq 2: ERROR: code 1, 'bad checksum'
```

A frame with a wrong last byte: **ERROR 1**, `bad checksum`, and the session *continues*: the next request is answered normally (the probe does not show that; `check_chapter.py` does). The text is part of the protocol: the human-readable word follows the code.

<!-- run: python3 probe.py ./out/kvd unknown-type -->
```text
$ python3 probe.py ./out/kvd unknown-type
seq 1: WELCOME: session 0x00001000, max value 64
seq 2: ERROR: code 2, 'unknown request'
```

An unknown type: **ERROR 2**, `unknown request`. That answer is the tool of the challenge (§24.13): because an unknown type is answered with this error and a *known* type is answered differently, you can **scan** a server for the types it understands. And:

<!-- run: python3 probe.py ./out/kvd seq-echo -->
```text
$ python3 probe.py ./out/kvd seq-echo
seq 1: WELCOME: session 0x00001000, max value 64
seq 200: NOTFOUND
```

A request numbered 200 after one numbered 1: the answer carries 200. The server echoes the sequence number and does not check it.

```text
              HELLO ok                         every request is answered once, in order
   (new) -------------------> (ready) <---------------------------------------------+
     |                           |  \_ SET / GET / DEL / LIST ... -> OK, VALUE, NOTFOUND, LISTING, ERROR
     | anything but HELLO        |
     |  or BYE -> ERROR 4        | BYE -> OK, then the server closes
     v                           v
   (still new)                (closed)          bad checksum / unknown type / bad payload: ERROR, state unchanged
```

(That a failed request *leaves the state unchanged* is what the probes showed for the three error kinds that were tried; I did not try them all in every state.)

## 24.7 Framing: where a message ends

The proxy's log hid something. TCP delivers a stream, and the log shows one line per *message* only because the client and server alternate. What the program itself sees is in the system calls (Chapter 13). With a server running, the TCP client's calls for a single `get`:

<!-- run: ./demos.sh tcp_strace -->
```text
$ ./demos.sh tcp_strace
socket(AF_INET, SOCK_STREAM, IPPROTO_IP) = 3
connect(3, {sa_family=AF_INET, sin_port=htons(18401), sin_addr=inet_addr("127.0.0.1")}, 16) = 0
write(3, "\1\1\0\7KVP\1kvc?", 12)       = 12
read(3, "\201\1\0\6", 4)                = 4
read(3, "\0\0\20\0\0@\330", 7)          = 7
write(3, "\3\2\0\5color)", 10)          = 10
read(3, "\203\2\0\0", 4)                = 4
read(3, "\205", 1)                      = 1
write(3, "\17\3\0\0\22", 5)             = 5
read(3, "\200\3\0\0", 4)                = 4
read(3, "\203", 1)                      = 1
+++ exited with 0 +++
```

Each answer is read in **two** `read` calls: first 4 bytes (`\201\1\0\6`: type `81`, seq 1, length 6), then the payload *plus the checksum* (7 bytes). That is the signature of a **length-prefixed** frame, and it tells you the header is fixed-size and the length field is in it, even for a protocol you have not captured. The other classic framing is the **delimiter**: read until a marker (a line end, a blank line). A server that does not frame is wrong: the probe `pipelined` sends `HELLO`, a `SET` and a `GET` in one single send, and the server must answer all three:

<!-- run: python3 probe.py ./out/kvd pipelined -->
```text
$ python3 probe.py ./out/kvd pipelined
seq 1: WELCOME: session 0x00001000, max value 64; seq 2: OK; seq 3: VALUE: 'v'
```

Three answers to one send: the boundaries came from the length field, not from how the bytes were sent.

## 24.8 UDP: the other transport

The server also listens on a UDP port with the same number. The client's `udp` mode shows the difference in the system calls:

<!-- run: ./demos.sh udp_strace -->
```text
$ ./demos.sh udp_strace
socket(AF_INET, SOCK_DGRAM, IPPROTO_IP) = 3
sendto(3, "KVP?", 4, 0, {sa_family=AF_INET, sin_port=htons(18401), sin_addr=inet_addr("127.0.0.1")}, 16) = 4
recvfrom(3, "KVP1 tcp=18401\n", 63, 0, NULL, NULL) = 15
KVP1 tcp=18401
+++ exited with 0 +++
```

`socket(AF_INET, SOCK_DGRAM, ...)`, then `sendto` and `recvfrom`: **no `connect`, no `read`/`write` pair, no stream**. The datagram is the four ASCII bytes `KVP?`, and the answer is *text*, `KVP1 tcp=18401` and a newline: a **discovery** message ("which protocol and which TCP port?"). A datagram that is anything else gets no answer at all:

<!-- run: python3 probe.py ./out/kvd udp-junk -->
```text
$ python3 probe.py ./out/kvd udp-junk
udp reply: (none within 1 s)
```

On TCP an unwelcome message gets an `ERROR`, or a closed connection; on UDP it gets silence, so a UDP client must have a timeout. The discovery answer carries the version of the protocol, `KVP1` (remember it: the challenge server says something else).

## 24.9 A real protocol: curl speaks HTTP

Everything so far was invented for the book. A real client is in the case study. Put the recording proxy between curl 8.23.0 (the stripped build of the running case study) and the tiny web server of Chapter 13, and fetch one file:

<!-- run: ./demos.sh http_log -->
```text
$ ./demos.sh http_log
C>S 88 b'GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1:18402\r\nUser-Agent: curl/8.23.0\r\nAccept: */*\r\n\r\n'
S>C 107 b'HTTP/1.0 200 OK\r\nServer: miniserver\r\nContent-Type: text/plain\r\nContent-Length: 22\r\n\r\nhello from the server\n'
```

A request of 88 bytes and a response of 107: **text**, not bytes with fields. The structure is still there:

```text
   request                                        response
   GET /hello.txt HTTP/1.1  CR LF                 HTTP/1.0 200 OK  CR LF           <- start line
   Host: 127.0.0.1:18402    CR LF                 Server: miniserver  CR LF        <- header fields
   User-Agent: curl/8.23.0  CR LF                 Content-Type: text/plain  CR LF     (name: value, one per line)
   Accept: */*              CR LF                 Content-Length: 22  CR LF
   CR LF                                          CR LF                            <- a blank line ends the header
                                                  hello from the server  LF        <- the body: Content-Length bytes
```

The framing is **delimiter and length**: the blank line (`\r\n\r\n`) ends the header, and the `Content-Length` header says how many body bytes follow (<!-- expect: ./demos.sh http_log => Content-Length: 22 -->22 here: "hello from the server" and a newline). The numbers can be checked: the request line is `GET /hello.txt HTTP/1.1` and the body is 22 bytes. (The response says `HTTP/1.0` because the tiny server does; curl's request says `HTTP/1.1`, as Chapter 13 found.) The standard is RFC 9112 (HTTP/1.1 message syntax); I did not fetch it for this chapter, and what the paragraph claims is what the capture shows. The same questions as for KVP apply: who speaks first (the client), what is answered with what (one response per request), what is remembered (nothing, in this exchange), and where a message ends. Real protocols answer the last one in a few ways: a length (here), a delimiter, a closed connection (HTTP/1.0 without a length), or chunks each with its own length. Which does a stripped server use? The `read` pattern in `strace` tells you, as in §24.7.

## 24.10 The specification, and an independent implementation

The result of §24.4 to §24.8 is a document. This table is the **specification** of KVP (what the file `kvp.py` says in code):

| item | value |
|---|---|
| transport | TCP (the protocol), UDP (discovery only), same port number |
| frame | `type` u8, `seq` u8, `length` u16 **big endian**, payload, `check` u8 = sum of all preceding bytes mod 256 |
| requests | 0x01 HELLO (`"KVP"`, version u8 = 1, name); 0x02 SET (klen u8, key, value); 0x03 GET (key); 0x04 DEL (key); 0x05 LIST (empty); 0x0f BYE (empty) |
| responses | 0x80 OK; 0x81 WELCOME (session u32 BE, max value u16 BE); 0x82 VALUE; 0x83 NOTFOUND; 0x84 LISTING (count u16 BE, then klen u8 + key each, in byte order); 0x8f ERROR (code u8, text) |
| seq | echoed in the response; not checked |
| state | HELLO first (BYE excepted); anything else before it: ERROR 4 |
| errors | 1 bad checksum, 2 unknown request, 3 value too long (> 64 bytes), 4 hello first, 5 bad hello, 6 bad payload, 7 store full (9th key) |
| UDP | `KVP?` answered by `KVP1 tcp=PORT` and a newline; anything else is ignored |

A specification is tested by building from it. `kvpclient.py` and `kvpserver.py` were written from the table and `kvp.py` only (never from the C code). The test, `matrix.py`, runs every client against every server through the recording proxy with the same script of eleven commands, including errors, a deletion of a missing key, and an overwrite: all four logs must be the same bytes.

<!-- run: python3 matrix.py -->
```text
$ python3 matrix.py
kvc (C)       -> kvd (C)       26 messages, 975 log bytes: same bytes as the first
kvpclient.py  -> kvd (C)       26 messages, 975 log bytes: same bytes as the first
kvc (C)       -> kvpserver.py  26 messages, 975 log bytes: same bytes as the first
kvpclient.py  -> kvpserver.py  26 messages, 975 log bytes: same bytes as the first
```

The independent client and the independent server each write exactly the bytes the originals do, **in every pairing**. That is stronger than "they interoperate": two programs can interoperate while writing different bytes, if each tolerates the other's habits. `check_chapter.py` goes further: 12 hand-made probes (the experiments of §24.6 and more) and 120 random sessions of valid and invalid requests in random order give byte-identical answers from the C server and the Python server. `make test` runs it, and it passes. What this *cannot* show is anything no input exercised: a frame length above 1024 (the C server drops the connection without an answer, and the probe `too-long` shows the Python one does the same: I chose to match, so the test proves nothing about what the *original* author intended), whether the session number changes between sessions (it was always `0x00001000`), and everything about timing.

## 24.11 The answer key

Now read `samples/kvd.c`. The header comment is the specification the server was written from, and yours should agree, with the usual three differences between what you measured and what was meant. The session number is a constant in the code, not a counter: you saw one value and could not know. The 1,024-byte limit on a payload appears nowhere on the wire until you send more. And the server stores 8 keys: you learned it from `store-full`, not from the protocol. These are the kinds of things a capture alone does not show; the program (or a very patient prober) does.

## 24.12 Guided exercises

Each has a solution in `book_002/exercises/solutions/ch24/` and is re-derived by `check_ch24.py`.

1. **The first frame by hand.** From `./demos.sh capture_hex` take the first line and name every byte's field. Compute the checksum yourself.
2. **A checksum by hand.** What are the bytes of a `GET` of the key `ab` with sequence number 9? Check against `kvp.encode`.
3. **Sequence numbers.** What does the server do if the client sends the same sequence number twice, or goes backwards? What does `kvc`'s counter do after 255?
4. **A stream has no messages.** Use `probe.py ... pipelined` and the `strace` of §24.7 to explain how the server finds where one frame ends. What does `man 7 tcp` say about record boundaries?
5. **Limits.** Find the longest value that can be stored and the number of keys the store holds. Which limit does the protocol announce, and where?
6. **UDP.** What happens when a datagram other than `KVP?` is sent? What would a client need that a TCP client does not?

## 24.13 Independent challenge: `kvd2`

`out/kvd2` (stripped) is a newer server. `out/kvc` still talks to it for the old commands. Discover **what is new**: the UDP discovery answer is your first clue; then use a program (`probe.py` is a starting point, and the technique of §24.6) to find every request type it accepts, what each new one does, and what response types it sends. Write a specification of the *differences* as a table, and test it with a client of your own. `samples/kvd.c` (compiled with `-DKVP2`) is the answer key. List what you could not determine from the outside.

## 24.14 Documentation exercise

1. In `man 7 tcp` and `man 7 udp`, find the sentences that say whether message boundaries are preserved, and relate each to the framing of KVP and its discovery.
2. In `man 2 recv`, find what `MSG_WAITALL` does, and what it still does not guarantee. Why does the client loop on `read` instead of trusting one call?
3. RFC 9293 defines TCP, RFC 768 UDP, and RFC 9112 the framing of HTTP/1.1 messages. Find in RFC 9112 how the end of a message body is determined, and check it against the capture of §24.9. (I did not fetch these RFCs here; the answers file says what the experiments show.)

## 24.15 Investigation report (template)

For each protocol: **name and transport; how you captured (tools, what was real and what reconstructed); the frame (fields, widths, order, checksum, framing); message types in both directions; the state machine; error behavior; what a normal client never sends and what happened; limits found; the independent implementation and its test; what you could not determine.** §24.10 is the model.

## 24.16 Summary

- TCP is a **stream** (boundaries not kept), UDP a **datagram** service: the first decides whether the protocol needs a length or a delimiter.
- On one machine without privileges, a **recording proxy** captures what matters; `tshark` can read a reconstructed capture, and says only what it knows (here: TCP).
- A frame is recovered by hypotheses tested on **every** captured frame (type, sequence number, big-endian length, checksum: sum modulo 256, where the xor matched only a few).
- **State and errors** are found by sending what a client would not: the answers define the protocol's rules, and a server's "unknown request" lets you scan for what it does know.
- Reading in two steps (header, then `length + 1` bytes) is what a length-prefixed frame looks like in `strace`.
- HTTP is the same ideas in text: a start line, header fields, a blank line, a `Content-Length` body.
- A specification is proved by an **independent client and server** that write the same bytes as the originals, and by random sessions that get identical answers; say what was *not* exercised.

**Carry forward.** Chapter 25 applies the same discipline to firmware, where the "protocol" is between the CPU and its hardware; Chapter 29 turns a specification like this one into a behavioral specification for a clean-room implementation; Chapter 31 returns to what you may and may not do to a service you did not write.
