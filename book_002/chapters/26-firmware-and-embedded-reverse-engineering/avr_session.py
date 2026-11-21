#!/usr/bin/env python3
"""avr_session.py FIRMWARE.bin TEXT... - start the firmware in QEMU's Arduino Uno machine, print what it says at start-up, then send each TEXT
(one byte at a time) and print the reply.  Uses Book 1's QEMU helper (book_001/chapters/29-arduino/qemu_avr.py).  Output is shown with repr()."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "book_001", "chapters", "29-arduino"))
from qemu_avr import Avr
with Avr(sys.argv[1]) as m:
    print("start-up:", repr(m.read_until(b"\n", 5)))
    for t in sys.argv[2:]:
        m.buf = b""
        m.send(t.encode())
        end = {"?": b"\n", "v": b"\n"}.get(t, t.encode()[:0])
        got = m.read_until(b"\n" if t in "?v" else bytes([t.encode()[0] + 1]), 3)
        print(f"sent {t!r}: {got!r}")
