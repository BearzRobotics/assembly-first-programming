# Documentation exercise — the reset state

Intel SDM Vol. 3, Table 12-1 (PDF page 3522 of the cached edition): after power-up or reset, `EIP = 0000FFF0H` and `CS` has selector
`F000H` with base `FFFF0000H`. `0xFFFF0000 + 0xFFF0 = 0xFFFFFFF0`. In QEMU, `info registers rip cs` before the first instruction prints
`rip 0xfff0` and `cs 0xf000`, and the far jump is at `0xfffffff0`: the measurement agrees with the manual. (gdb does not show
the hidden base: it is the address the bytes were read from that proves it.) `check_ch16.py` extracts the table's text and compares.
