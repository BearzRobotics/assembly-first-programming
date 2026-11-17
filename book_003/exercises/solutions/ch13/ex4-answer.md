# Exercise 4: how many bytes before EAGAIN

`fill.zig`: a listener that accepts and never reads; a client in non-blocking mode that sends 4096-byte chunks until
`send` returns `EAGAIN`, and prints the total. One run on the machine that wrote this chapter: **2,643,968 bytes**.
`check_ch13.py` only requires that the number is above 100,000 and below 64 MiB.

The number is the room in two buffers, the client's send buffer and the server socket's receive buffer, and Linux
resizes both while the connection is busy (`man 7 tcp`: `tcp_wmem`, `tcp_rmem`, with minimum, default and maximum; the
window the receiver advertises limits how much the sender may have in flight). It depends on the kernel version,
its settings, the memory pressure and the connection's history. It is not a constant of nature, which is why programs
must handle `EAGAIN` instead of assuming a size.
