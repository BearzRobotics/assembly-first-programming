#!/usr/bin/env python3
"""Write a 512-byte boot sector that prints "OK" on QEMU's debug console (port 0xe9), then exits QEMU through
the isa-debug-exit device (port 0xf4) with code 0 -> host exit status 1.  usage: mkboot.py OUT.img [PORT]   (PORT 0x3f8 prints on the first serial port instead; default 0xe9)"""
import sys
port = int(sys.argv[2], 0) if len(sys.argv) > 2 else 0xE9
print_ops = (bytes([0xBA]) + port.to_bytes(2, "little") + bytes([0xB0, ord("O"), 0xEE, 0xB0, ord("K"), 0xEE]))   # mov dx,port ; mov al,'O' ; out dx,al ; mov al,'K' ; out dx,al
code = print_ops + bytes([
              0xB0, 0x00, 0xE6, 0xF4,          # mov al,0   ; out 0xf4,al   (isa-debug-exit: status = (al<<1)|1)
              0xF4, 0xEB, 0xFD])               # hlt ; jmp $-1
sector = code + bytes(510 - len(code)) + b"\x55\xaa"
open(sys.argv[1], "wb").write(sector)
