# Chapter 9, exercise 3: decode a connection by hand

`./labserver.sh ./gdbb.sh ../../exercises/solutions/ch09/ex3-bytes.gdb out/curl-stripped -s http://127.0.0.1:18087/hello.txt` prints the eight bytes

```text
0x7ffffffe....:	0x02	0x00	0x46	0xa7	0x7f	0x00	0x00	0x01
```

(the stack address on the left varies with the environment). A `struct sockaddr_in` is: the family as a little-endian 16-bit number, the port as a **big-endian** 16-bit number, the address as four bytes in network order.

- `02 00` = 0x0002 = `AF_INET`.
- `46 a7` = 0x46a7 = **18087**: the port of the URL.
- `7f 00 00 01` = **127.0.0.1**.
