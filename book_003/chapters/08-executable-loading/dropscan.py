#!/usr/bin/env python3
"""dropscan.py - start each guest under eload with one auxiliary-vector entry left out, and report what happens.
Usage: dropscan.py [GUEST...]   (default: the table of section 8.9)"""
import os
import signal
import subprocess
import sys

TOOL = "zig-out/bin/eload"
GUESTS = ["out/hello_static", "zig-out/bin/zigstd", "out/hello_dyn"]
ENTRIES = [(3, "PHDR"), (4, "PHENT"), (5, "PHNUM"), (6, "PAGESZ"), (7, "BASE"), (9, "ENTRY"), (16, "HWCAP"), (23, "SECURE"), (25, "RANDOM"), (31, "EXECFN"), (33, "SYSINFO_EHDR")]


def outcome(guest, drop):
    r = subprocess.run([TOOL, "--drop", str(drop), guest], capture_output=True, text=True, timeout=60,
                       preexec_fn=lambda: __import__("resource").setrlimit(__import__("resource").RLIMIT_CORE, (0, 0)))
    if r.returncode < 0:
        return signal.Signals(-r.returncode).name
    return "ok" if r.returncode == 0 and "hello" in r.stdout else "exit %d" % r.returncode


def main():
    guests = sys.argv[1:] or GUESTS
    print("%-18s" % "dropped" + "".join("%-16s" % os.path.basename(g) for g in guests))
    for k, name in ENTRIES:
        print("%-18s" % ("AT_%s (%d)" % (name, k)) + "".join("%-16s" % outcome(g, k) for g in guests))


if __name__ == "__main__":
    main()
