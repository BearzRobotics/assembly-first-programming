#!/usr/bin/env python3
"""rvrun.py - run a RISC-V firmware of this chapter on QEMU's `virt` machine, headless, and print its serial output.

    python3 rvrun.py fw-rv64            runs zig-out/bin/fw-rv64.elf
The firmware ends by writing 0x5555 to the sifive_test device ("pass": QEMU exits 0) or (code << 16) | 0x3333 ("fail": QEMU exits with
`code`). A firmware that hangs is stopped after 30 seconds and the exit status says so (124)."""
import os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))


def run(name, timeout=30):
    elf = os.path.join(HERE, "zig-out", "bin", name + ".elf")
    p = subprocess.run(["timeout", str(timeout), "qemu-system-riscv64", "-machine", "virt", "-bios", "none", "-kernel", elf,
                        "-nographic", "-serial", "stdio", "-monitor", "none", "-display", "none"], capture_output=True)
    return p.stdout.decode(errors="replace").replace("\r\n", "\n"), p.returncode


if __name__ == "__main__":
    out, rc = run(sys.argv[1])
    print(out, end="")
    if rc != 0:
        print(f"[qemu exit status {rc}]")
