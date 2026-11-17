# Challenge: the relay

`relay.zig`. Each client connection and its upstream connection form a **pair of sides**. A side owns the buffer of bytes
*read from it* that are waiting to be *written to the other side*. `move(pair, from)` does as much as it can without
blocking: finish writing the buffer, else read more, else (end of file seen, buffer empty) pass the end on with
`shutdown(other, SHUT_WR)`. The epoll interest for a socket is rebuilt after each event: `EPOLLIN` only while its own
buffer is empty and it has not ended (back-pressure: do not read what you cannot forward), `EPOLLOUT` only while the
*other* side's buffer holds bytes for this socket. A direction that is stalled therefore stalls only itself.

`check_ch13.py` puts the relay between `znet tcp --bytes 3000000` and `znet serve` (3,000,000 bytes, 0 mismatches), and
the half-close test is the same run: `znet tcp` shuts down its write side after sending, and still receives all the echo.
