# Exercise 1: the `sockaddr_in` of 192.168.1.20:8080

```text
02 00 1f 90 c0 a8 01 14 00 00 00 00 00 00 00 00
```

- `02 00`: `AF_INET` = 2, a host-order `u16` (little-endian on x86-64).
- `1f 90`: port 8080 = 0x1f90, **big-endian**.
- `c0 a8 01 14`: 192 = 0xc0, 168 = 0xa8, 1, 20 = 0x14, in the order written.
- eight zero bytes of padding (16 bytes in all).

Check: `addr 192.168.1.20:8080` prints exactly this (`check_ch13.py` compares).
