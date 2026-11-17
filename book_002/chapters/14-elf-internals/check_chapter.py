#!/usr/bin/env python3
"""check_chapter.py - the tests of Chapter 14 itself (run `make` first): elfparse.py against readelf, and the facts the text states."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
import elfparse  # noqa: E402

bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, **k)
    return r.stdout + r.stderr


FILES = ["out/elfdemo", "out/elfdemo_nopie", "out/elfdemo_static", "out/elfdemo_staticpie", "out/libgreet.so", "out/plugin", "out/curl"]

# 1. elfparse.py agrees with readelf
for f in FILES:
    e = elfparse.Elf(f)
    h = run("readelf", "-hW", f)
    num = lambda label: int(re.search(label + r":\s+(\d+)", h).group(1))
    entry = int(re.search(r"Entry point address:\s+(0x[0-9a-f]+)", h).group(1), 16)
    check(e.phnum == num("Number of program headers") and e.shnum == num("Number of section headers") and e.entry == entry
          and e.shoff == num("Start of section headers") and e.shstrndx == num("Section header string table index"),
          f"{f}: header fields agree with readelf -h")
    # program headers: type, offset, vaddr, filesz, memsz, flags
    rows = []
    for l in run("readelf", "-lW", f).splitlines():
        m = re.match(r"\s+([A-Z_]+)\s+(0x[0-9a-f]+) (0x[0-9a-f]+) 0x[0-9a-f]+ (0x[0-9a-f]+) (0x[0-9a-f]+) ([R ][W ][E ])\s+0x", l)
        if m:
            rows.append((m.group(1), int(m.group(2), 16), int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16), m.group(6).strip()))
    mine = [(p["type"], p["offset"], p["vaddr"], p["filesz"], p["memsz"], elfparse.flags(p["flags"]).strip()) for p in e.phdrs]
    check(rows == mine, f"{f}: {len(rows)} program headers agree with readelf -l")
    # sections: name, addr, size
    srows = []
    for l in run("readelf", "-SW", f).splitlines():
        m = re.match(r"\s+\[\s*(\d+)\]\s+(\S*)\s+(\S+)\s+([0-9a-f]{16}) ([0-9a-f]+) ([0-9a-f]+)", l)
        if m:
            srows.append((m.group(2), int(m.group(4), 16), int(m.group(6), 16)))
    check(srows == [(s["name"], s["addr"], s["size"]) for s in e.sections], f"{f}: {len(srows)} sections agree with readelf -S")
    # dynamic: needed, soname, runpath
    d = run("readelf", "-dW", f)
    want = re.findall(r"\((NEEDED|SONAME|RUNPATH|RPATH)\)\s+[^\[]*\[(.*)\]", d)
    got = []
    for tag, val in e.dynamic():
        n = elfparse.DT.get(tag)
        if n in ("NEEDED", "SONAME", "RUNPATH", "RPATH"):
            got.append((n, e.dynstr(val)))
    check(want == got, f"{f}: NEEDED/SONAME/RUNPATH agree with readelf -d")
    if e.dynamic():
        ds = []
        for l in run("readelf", "--dyn-syms", "-W", f).splitlines():
            m = re.match(r"\s+\d+:\s+[0-9a-f]+\s+\d+\s+\S+\s+\S+\s+\S+\s+\S+\s*(\S*)", l)
            if m:
                ds.append(m.group(1).split("@")[0])
        mine_names = [s["name"] for s in e.dynsyms()]
        check(ds == mine_names, f"{f}: {len(mine_names)} dynamic symbols agree with readelf --dyn-syms")
        rel = []
        for l in run("readelf", "-rW", f).splitlines():
            m = re.match(r"([0-9a-f]{16})\s+[0-9a-f]{16} (R_X86_64_\w+)", l)
            if m:
                rel.append((int(m.group(1), 16), m.group(2)))
        check(sorted(rel) == sorted((r["offset"], r["type"]) for r in e.relocs()), f"{f}: {len(rel)} relocations agree with readelf -r")

# 2. the program: prints the same in every build, and the stripped and section-less files run
want = ["elf demo: libgreet 1, cube(3) = 27, *tp = 30", "hello, reader (304)", "greet returned 101, greet_count is 101"]
for f in ("out/elfdemo", "out/elfdemo_nopie", "out/elfdemo_static", "out/elfdemo_staticpie", "out/elfdemo_stripped", "out/elfdemo_nosections"):
    check(run("./" + f).splitlines() == want, f"{f} prints the three expected lines")
check("no sections" in run("readelf", "-S", "out/elfdemo_nosections"), "elfdemo_nosections has no section headers")
a = elfparse.Elf("out/elfdemo_nosections")
b = elfparse.Elf("out/elfdemo_stripped")
check(a.sections == [] and a.phdrs == b.phdrs, "elfdemo_nosections: same program headers as the stripped file, no sections")
check(open("out/elfdemo_nosections", "rb").read()[:0x28] == open("out/elfdemo_stripped", "rb").read()[:0x28], "strip_sections.py changed only section-header fields (the first 0x28 bytes are equal)")
with open("out/elfdemo_nosections", "rb") as x, open("out/elfdemo_stripped", "rb") as y:
    dx, dy = x.read(), y.read()
check(len(dx) == len(dy) and sum(1 for p, q in zip(dx, dy) if p != q) <= 8 + 6, "strip_sections.py: at most 14 bytes differ (e_shoff and three 16-bit fields)")

# 3. the kinds of 14.8
k = {os.path.basename(f): elfparse.kind(f) for f in ("out/elfdemo", "out/elfdemo_nopie", "out/elfdemo_static", "out/elfdemo_staticpie", "out/libgreet.so", "out/libgreet.o")}
check(k["elfdemo"].startswith("DYN  interp=yes") and k["elfdemo_nopie"].startswith("EXEC interp=yes") and k["elfdemo_static"].startswith("EXEC interp=no  dynamic=no")
      and k["elfdemo_staticpie"].startswith("DYN  interp=no  dynamic=yes") and k["libgreet.so"].endswith("DF_1_PIE=no") and k["libgreet.o"].startswith("REL"), "the six kinds of 14.8")

# 4. relocations of 14.6
e = elfparse.Elf("out/elfdemo")
rel = e.relocs()
syms = {s.split()[-1]: int(s.split()[0], 16) for s in run("nm", "out/elfdemo").splitlines() if len(s.split()) == 3}
tp = [r for r in rel if r["offset"] == syms["tp"]]
check(len(tp) == 1 and tp[0]["type"] == "R_X86_64_RELATIVE" and tp[0]["addend"] == syms["table"] + 8, "tp has a RELATIVE record whose addend is &table[2]")
check(syms.get("__dso_handle") == 0x4008 and any(r["offset"] == 0x4008 and r["addend"] == 0x4008 for r in rel), "0x4008 is __dso_handle and points at itself")
copies = sorted(r["sym"] for r in rel if r["type"] == "R_X86_64_COPY")
check(copies == ["greet_banner", "greet_count"], "COPY relocations: greet_banner and greet_count")
check(sorted(r["sym"] for r in rel if r["type"] == "R_X86_64_JUMP_SLOT") == ["__printf_chk", "greet"], "JUMP_SLOT relocations: greet and __printf_chk")
out = run("gdb", "-batch", "-ex", "break main", "-ex", "run", "-ex", "x/gx (long)&tp", "out/elfdemo")
check("0x555555558020 <tp>:" in out and "0x0000555555558018" in out, "under gdb, tp holds base 0x555555554000 + 0x4018")
check(syms["tp"] == 0x4020 and run("readelf", "-x", ".data", "out/elfdemo").count("18400000 00000000") == 1, "the file stores the addend 0x4018 in tp's slot")

# 5. libgreet: the hidden symbol
o = run("readelf", "-sW", "out/libgreet.o")
so = run("readelf", "-sW", "out/libgreet.so")
check(re.search(r"FUNC\s+GLOBAL HIDDEN\s+\d+ helper", o) is not None and re.search(r"FUNC\s+LOCAL\s+DEFAULT\s+\d+ helper", so) is not None
      and "helper" not in run("readelf", "--dyn-syms", "-W", "out/libgreet.so"), "helper: GLOBAL HIDDEN in the object, LOCAL in the library, absent from .dynsym")

# 6. stripping
check("no symbols" in run("nm", "out/elfdemo_stripped") and " U greet" in run("nm", "-D", "out/elfdemo_stripped"), "stripped: nm has no symbols but nm -D still lists greet")
check(run("nm", "out/elfdemo_nopie").count("\n") == 36 and run("nm", "-D", "out/elfdemo_nopie").count("\n") == 6, "nm: 36 symbols, 6 dynamic symbols (non-PIE)")
check("square" not in run("nm", "out/elfdemo_nopie"), "square was inlined: no symbol")

# 7. curl (the case study): 14.10
c = elfparse.Elf("out/curl")
counts = {}
for r in c.relocs():
    counts[r["type"]] = counts.get(r["type"], 0) + 1
check(counts == {"R_X86_64_RELATIVE": 1765, "R_X86_64_64": 5, "R_X86_64_GLOB_DAT": 15, "R_X86_64_COPY": 3, "R_X86_64_JUMP_SLOT": 101}, "curl: 1765 RELATIVE, 101 JUMP_SLOT, ... relocations")
check([c.dynstr(v) for t, v in c.dynamic() if t == 1] == ["libc.so.6"], "curl needs only libc.so.6")

# 8. the loader's init order and the bindings
ld = run("env", "LD_DEBUG=libs", "./out/elfdemo")
inits = re.findall(r"calling init: (\S+)", ld)
check([os.path.basename(i) for i in inits] == ["ld-linux-x86-64.so.2", "libc.so.6", "libgreet.so"], "init order: ld.so, libc, libgreet")

# 9. the challenge library works through dlopen
ph = run("./out/plugin_host", "./out/plugin")
check(ph.splitlines() == ["plug_run(16) = 8.0", "closing after 1 calls", "apply is not exported"], "plugin_host output")

print("FAIL" if bad else "pass")
sys.exit(1 if bad else 0)
