# Chapter 24, exercise 6: UDP

`kvc udp PORT` sends one datagram, `KVP?` (four ASCII bytes), and gets `KVP1 tcp=PORT\n` back: **text**, no frame, no checksum of ours (UDP has its own) and no connection (`socket(AF_INET, SOCK_DGRAM)`, then `sendto` and `recvfrom`, no `connect`;
`./demos.sh udp_strace`). A datagram that is anything else, such as `hello?` (`python3 probe.py ./out/kvd udp-junk`), gets **no answer**: the client would wait for ever, so it needs a timeout, which
TCP would have reported as a closed connection. The same server answers on the same *number* for TCP and UDP because they are different port spaces. (Evidence: `check_ch24.py`, exercise 6.)
