# Documentation exercise: MSG_TRUNC

`man 2 recv` (Linux man-pages): "`MSG_TRUNC` (since Linux 2.2): For raw (`AF_PACKET`), Internet datagram (since Linux
2.4.27/2.6.8), netlink ... sockets: return the real size of the packet or datagram, even when it was longer than the
passed buffer." In the `msg_flags` description it is also the flag that *reports* truncation. Prediction: the 3-byte
datagram of section 13.5 read into a 1-byte buffer returns 3, not 1. For a **different** datagram in `doc_trunc.zig`
(6 bytes, 1-byte buffer) the call returns **6**, and the program prints
`buffer 1 byte, datagram 6 bytes, recv with MSG_TRUNC returned 6`. Without the flag the same call returns 1. The
flag has a different meaning for TCP (`man 7 tcp`).
