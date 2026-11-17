#!/usr/bin/env python3
"""qemu_trace.py - boot Chapter 18's kernel with one scenario under QEMU's own event log and print what the emulator saw.

    python3 -I qemu_trace.py SCENARIO        e.g.  pf   (page fault)   div0   gp   ud

QEMU option `-d int` writes a line for every interrupt or exception the guest takes (`-D FILE` says where): the vector (v=), the error
code (e=), the privilege level (cpl=), the instruction that faulted (IP=) and, for a page fault, CR2 (the address). This is the emulator's
view; the guest's own report (its serial output) is printed after it so that the two can be compared."""
import os
import re
import subprocess
import sys
import tempfile

CH17 = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "17-building-a-bootloader")
CH18 = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "18-interrupts-and-exceptions")
sys.path.insert(0, CH17)
import qemu_boot  # noqa: E402


def main(scenario):
    with tempfile.TemporaryDirectory(prefix="qt") as tmp:
        img = qemu_boot.with_cmdline(os.path.join(CH18, "out", "disk.img"), f"scenario={scenario}", tmp)
        log = os.path.join(tmp, "qemu.log")
        args = qemu_boot.qemu_args(img, ["-d", "int", "-D", log])
        p = subprocess.run(args, capture_output=True, text=True, timeout=120, stdin=subprocess.DEVNULL)
        events = re.findall(r"^\s*\d+: v=([0-9a-f]{2}) e=([0-9a-f]{4}) i=(\d) cpl=(\d) IP=([0-9a-f]{4}):([0-9a-f]+) pc=[0-9a-f]+ SP=\S+ (?:CR2=([0-9a-f]+)|env)",
                            open(log).read(), re.M)
        # the guest runs in 64-bit mode after boot; keep only the events its own kernel took (cpl 0 with a 64-bit IP) of the scenario's vector
        for v, e, i, cpl, cs, ip, cr2 in events:
            if int(ip, 16) > 0xffff and v not in ("20",):
                extra = f" cr2 0x{int(cr2, 16):x}" if cr2 else ""
                print(f"QEMU saw: vector 0x{v} error code 0x{e} cpl {cpl}{extra}")
        print(f"guest said (serial): {[l for l in p.stdout.splitlines() if 'vector' in l.lower() or 'exception' in l.lower()][:3]}")
        return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
