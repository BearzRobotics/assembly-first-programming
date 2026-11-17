#!/usr/bin/env python3
"""scenario.py [--disk IMG] [--elf KERNEL.elf] [--symbolize] [--int-log] NAME - run one scenario of the kernel and show what it printed.

  NAME          the scenario (int3, timer, div0, pf, gp, ud, none): it is written into the command line sector as scenario=NAME
  --symbolize   rewrite  rip=100d96  as  rip=trigger_div0+6  using the symbol table of the kernel ELF file (nm -n)
  --int-log     run with QEMU's own log of exceptions and interrupts (-d int) and show those records instead:
                one line per event: its vector (v=), error code (e=), whether it was a software `int` (i=1), and where"""
import os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "17-building-a-bootloader"))
import qemu_boot


def symbols(elf):
    out = subprocess.run(["nm", "-n", elf], capture_output=True, text=True).stdout
    syms = [(int(a, 16), n) for a, t, n in (l.split() for l in out.splitlines() if len(l.split()) == 3) if t in "tT"]
    return syms


def where(addr, syms):
    best = None
    for a, n in syms:
        if a <= addr:
            best = (a, n)
        else:
            break
    return f"{best[1]}+{addr - best[0]}" if best else f"{addr:x}"


def main(argv):
    disk, elf, sym, intlog = os.path.join(HERE, "out/disk.img"), os.path.join(HERE, "zig-out/bin/kernel"), False, False
    rest = []
    it = iter(argv)
    for a in it:
        if a == "--disk": disk = next(it)
        elif a == "--elf": elf = next(it)
        elif a == "--symbolize": sym = True
        elif a == "--int-log": intlog = True
        else: rest.append(a)
    name = rest[0]
    syms = symbols(elf) if (sym or intlog) else None
    with tempfile.TemporaryDirectory() as tmp:
        extra = ["-d", "int", "-D", os.path.join(tmp, "q.log")] if intlog else []
        st, text = qemu_boot.boot(disk, cmdline=f"scenario={name}", extra=extra)
        if intlog:
            for line in open(os.path.join(tmp, "q.log"), errors="replace"):
                m = re.match(r"\s*\d+: v=([0-9a-f]{2}) e=([0-9a-f]{4}) i=(\d) cpl=(\d) IP=([0-9a-f]{4}):([0-9a-f]{16})", line)
                if m and int(m.group(1), 16) < 0x30 and int(m.group(6), 16) >= 0x100000:
                    v, e, i, _, cs, ip = m.groups()
                    print(f"v={v} e={e} {'int' if i == '1' else 'fault'} at {where(int(ip, 16), syms)}")
            print(f"[guest exit code {qemu_boot.exit_code(st)}]")
            return
    for line in text.splitlines():
        if line.startswith("loader:"):
            continue
        if sym:
            line = re.sub(r"rip=([0-9a-f]+)", lambda m: f"rip={where(int(m.group(1), 16), syms)}", line)
        print(line)
    print(f"[guest exit code {qemu_boot.exit_code(st)}]")


if __name__ == "__main__":
    main(sys.argv[1:])
