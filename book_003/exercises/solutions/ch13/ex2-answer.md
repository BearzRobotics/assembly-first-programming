# Exercise 2: a UDP echo

`udp_echo.zig`. The server remembers nothing between datagrams: `recvfrom` also returns the sender's address, and `sendto`
sends the reply to that address. The client `connect`s its UDP socket (which only fixes the peer) so it can use plain
`send` and `recv`, and it waits at most 500 ms for each echo with `poll`, because a datagram may be lost and UDP will not
say so. Three arguments make three datagrams and three echoes (`echo: a`, `echo: bb`, `echo: ccc`); the boundaries are kept.
