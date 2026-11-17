# Exercise 5: how far does the EDU device's DMA reach?

Prediction from the documentation ("One 4096 bytes long buffer at offset 0x40000 is available in the EDU device"): up to 4096 bytes work; more does not. The documentation does not say *how* it fails.

Experiment (`ex5_dmalimit.zig`, run under QEMU 10.2.1 with the chapter's `qrun.py` machine): 64 bytes and 4096 bytes come back intact; 4097 and 5000 bytes do not: the transfer is silently refused (the command register's start bit clears, the data does not move, the destination still holds the bytes it started with). No error is reported anywhere: a driver that does not check the size itself never finds out.
