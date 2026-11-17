#!/usr/bin/env python3
"""check_ch06.py - build and run the Chapter 6 solutions and compare with the expected output (run `make` in the chapter first)."""
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "06-virtual-memory")
LIB = os.path.join(CH, "src", "lib.zig")
failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=600, **kw)


subprocess.run(["zig", "build"], cwd=CH, check=True, capture_output=True)
work = tempfile.mkdtemp(prefix="ch06-")


def build_run(name, uses_lib=True):
    exe = os.path.join(work, name)
    mods = f"--dep lib -Mroot={HERE}/{name}.zig -Mlib={LIB}" if uses_lib else f"-Mroot={HERE}/{name}.zig"
    p = sh(f"zig build-exe -O ReleaseSafe {mods} -femit-bin={exe} --cache-dir {work}/cache", cwd=work)
    if p.returncode != 0:
        check(False, f"{name} builds", p.stderr)
        return ""
    return sh(exe, cwd=work).stdout


vmmap = os.path.join(CH, "zig-out", "bin", "vmmap")

# ex1: a dynamically linked process has libc and the loader mapped, each in several pieces
proc = subprocess.Popen(["sleep", "30"])
time.sleep(0.3)
table = sh(f"{vmmap} {proc.pid}").stdout
summ = sh(f"{vmmap} --summary {proc.pid}").stdout
proc.kill()
proc.wait()
libc = [l for l in table.split("\n") if "libc.so" in l]
kinds = {l.split()[4] for l in libc}
check("[stack]" in table and {"text", "rodata", "data"} <= kinds and "ld-linux" in table and table.count("\n") > 15,
      "ex1: sleep has [stack], libc.so (text, rodata, data pieces), the loader, and many more mappings than a static program", (kinds, summ))
check(os.path.exists(os.path.join(HERE, "ex1-answer.md")), "ex1: answer file present")

# ex2: stack overflow caught on an alternate stack
out = build_run("ex2_stack_overflow", False)
check(out == "stack overflow caught: depth reached 1000: true; the handler ran on the alternate stack: true\n", "ex2: stack overflow caught on the alternate stack", out)

# ex3: read faults, then write faults
out = build_run("ex3_read_then_write")
check(out == "reading 64 untouched pages: faults 64, pages in memory after: 64\nthen writing them: faults 64\n",
      "ex3: reading maps the shared zero page (a fault each); writing replaces it (a second fault each)", out)

# ex4: the cost of fork is the pages written
out = build_run("ex4_cow_cost")
check(out == "parent touched 16384 pages; pages in memory: 16384\nthe child wrote to 1638 pages and took at least that many faults: true\n"
      "but far fewer than one per page of the parent: true\nthe parent's own pages are untouched by the child's writes: true\n", "ex4: a child that writes a tenth of 64 MiB faults about a tenth of the pages", out)

# ex5: line count through a mapping
out = build_run("ex5_mapcount")
check(out == "1000 lines in 15890 bytes\n", "ex5: 1000 lines counted through a mapping", out)

# challenge: reserve a gigabyte, commit as needed
out = build_run("challenge_arena")
check(out == "reserved 1073741824 bytes; committed 0; pages in memory 0\n"
      "after 5 MiB allocated and written: committed 5242880; pages in memory 1280 (5 MiB is 1280 pages)\na 2 GiB request fails: true\n",
      "challenge: reserved 1 GiB, committed 5 MiB, 1280 pages in memory", out)

# documentation exercise
out = build_run("doc_mmap_tail")
check(out == "the tail of the file's last page reads as zeros: true\na write there does not change the file's size: true\n"
      "reading the page beyond the end of the file kills the child with signal 7 (BUS)\n", "doc: mmap(2): zeroed tail, size unchanged, SIGBUS beyond the file", out)

sys.exit(1 if failed else 0)
