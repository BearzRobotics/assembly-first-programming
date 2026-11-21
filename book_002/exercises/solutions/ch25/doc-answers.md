# Chapter 25, documentation exercise

1. `man 7 tcp`: "It provides a reliable, stream-oriented, full-duplex connection ... TCP does not preserve record boundaries." `man 7 udp`: "It implements a connectionless, unreliable datagram packet service."
   Why `kvc` reads in two steps: `read(3, buf, 4)` may return fewer than 4 bytes (the stream can be cut anywhere), which is why the client loops until it has them.
2. `man 2 recv`: `MSG_WAITALL` "requests that the operation block until the full request is satisfied", but "the call may still return less data than requested if a signal is caught, an error or disconnect occurs", so even with
   the flag a program has to check the count. (Neither `kvc` nor `kvd` uses the flag: they loop.)
3. RFC 9293 defines TCP and RFC 768 UDP; RFC 9112 defines HTTP/1.1 message framing (start line, header fields, blank line, body by `Content-Length` or chunked). (These RFCs were not fetched in this session: the claims of the chapter
   about HTTP are verified by the curl capture of §25.8, not by the RFC text.)
