#!/usr/bin/env python3
"""check_ch15.py - re-derive the Chapter 15 solutions from the samples (run `make` in chapters/15-elf-internals first)."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "15-elf-internals")
os.chdir(CH)
sys.path.insert(0, CH)
import elfparse  # noqa: E402

bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, **k)
    return r.stdout + r.stderr


# ex1
e = elfparse.Elf("out/elfdemo_nopie")
loads = [p for p in e.phdrs if p["type"] == "LOAD"]
end = max(p["vaddr"] + p["memsz"] for p in loads)
check(len(loads) == 4 and loads[0]["vaddr"] == 0x400000 and end == 0x404160 and end - 0x400000 == 16736, "ex1: image 0x400000-0x404160, 16,736 bytes")
rw = loads[3]
bss = [s for s in e.sections if s["name"] == ".bss"][0]
check(rw["memsz"] - rw["filesz"] == 0x128 and bss["size"] == 0x120 and bss["addr"] - (rw["vaddr"] + rw["filesz"]) == 8, "ex1: 0x128 zero bytes = .bss (0x120) + 8 bytes of alignment")
# ex2
d = run(sys.executable, "-I", "elfparse.py", "out/elfdemo", "dynamic").splitlines()
check(d[:3] == ["NEEDED       libgreet.so", "NEEDED       libc.so.6", "RUNPATH      $ORIGIN"], "ex2: NEEDED libgreet.so, libc.so.6, RUNPATH $ORIGIN")
und = sorted(l.split()[-1].split("@")[0] for l in run("nm", "-D", "out/elfdemo").splitlines() if re.match(r"\s+[UwV]\s", l))
check(und == sorted(["greet", "__printf_chk", "__libc_start_main", "__cxa_finalize", "__gmon_start__", "_ITM_registerTMCloneTable", "_ITM_deregisterTMCloneTable"]), "ex2: the undefined symbols")
with tempfile.TemporaryDirectory() as t:
    shutil.copy("out/elfdemo", t + "/elfdemo")
    msg = run(t + "/elfdemo")
check("error while loading shared libraries: libgreet.so: cannot open shared object file: No such file or directory" in msg, "ex2: the loader's error names libgreet.so")
# ex3
e = elfparse.Elf("out/elfdemo")
rel = e.relocs()
sec = {s["name"]: s for s in e.sections}
slot = [r for r in rel if r["type"] == "R_X86_64_JUMP_SLOT"][0]
check(slot["sym"] == "greet" and slot["offset"] == 0x3fc8 and sec[".got"]["addr"] == 0x3fb0 and sec[".got"]["size"] == 0x50
      and (slot["offset"] - sec[".got"]["addr"]) // 8 == 3, "ex3: the greet JUMP_SLOT is entry 3 of .got")
check([r for r in rel if r["offset"] == 0x4020][0]["addend"] == 0x4010 + 8, "ex3: tp's addend is &table[2]")
# ex4
S = os.path.join(HERE, "ex4-compare-phdrs.py")
o = run(sys.executable, "-I", S, "out/curl", "out/libgreet.so").splitlines()
check(o == ["curl: 14 program headers, 4 LOAD, flags ['R', 'R E', 'R', 'RW'], same as readelf: True",
            "libgreet.so: 11 program headers, 4 LOAD, flags ['R', 'R E', 'R', 'RW'], same as readelf: True"], "ex4: elfparse and readelf agree on curl and libgreet.so")
# ex5
a, b = elfparse.Elf("out/elfdemo_nosections"), elfparse.Elf("out/elfdemo_stripped")
check(a.dynamic() == b.dynamic() and len(a.relocs()) == len(b.relocs()) == 13, "ex5: the same dynamic section and 13 relocations without sections")
check("There are no sections" in run("readelf", "-S", "out/elfdemo_nosections") and "no static relocations" in run("readelf", "-rW", "out/elfdemo_nosections") and run("readelf", "-rW", "--use-dynamic", "out/elfdemo_nosections").count("R_X86_64_") == 13, "ex5: readelf -S finds none, readelf -r needs --use-dynamic and then lists the 13")
# ex6
lines = {l.split()[0]: l for l in run(sys.executable, "-I", os.path.join(HERE, "ex6-survey.py"), "out").splitlines()}
check("needed=libgreet.so,libc.so.6 rpath=$ORIGIN execstack=no" in lines["elfdemo"] and "needed=libgreet.so,libc.so.6 rpath=$ORIGIN execstack=no" in lines["elfdemo_stripped"], "ex6: elfdemo and elfdemo_stripped")
check(lines["elfdemo_static"].startswith("elfdemo_static") and "EXEC interp=no  dynamic=no  DF_1_PIE=no needed=- rpath=- execstack=no" in lines["elfdemo_static"], "ex6: the static executable")
check("needed=libc.so.6 rpath=- execstack=no" in lines["libgreet.so"] and "needed=libm.so.6,libc.so.6 rpath=/opt/plug/lib" in lines["plugin"], "ex6: libgreet.so and plugin")
check("REL" in lines["libgreet.o"] and "n/a" in lines["libgreet.o"], "ex6: an object file has no program headers")
check("elfdemo_nosections" in lines and "curl" in lines, "ex6: the section-less file and curl are in the survey")
# challenge
p = elfparse.Elf("out/plugin")
dyn = {elfparse.DT.get(t): v for t, v in p.dynamic() if elfparse.DT.get(t) not in ("NEEDED",)}
needed = [p.dynstr(v) for t, v in p.dynamic() if t == 1]
check(p.dynstr(dyn["SONAME"]) == "libplug.so.3" and needed == ["libm.so.6", "libc.so.6"] and p.dynstr(dyn["RUNPATH"]) == "/opt/plug/lib", "challenge: soname, needed, runpath")
exports = sorted(l.split()[-1] for l in run("nm", "-D", "--defined-only", "out/plugin").splitlines() if not l.split()[-1].startswith("PLUG_"))
check(exports == sorted(["plug_calls@@PLUG_2.0", "plug_close@@PLUG_1.0", "plug_open@@PLUG_1.0", "plug_run@@PLUG_2.0", "plug_run_old@@PLUG_1.0", "plug_version@@PLUG_1.0"]), "challenge: six exports with versions")
check(dyn["INIT_ARRAYSZ"] == 16 and dyn["FINI_ARRAYSZ"] == 16, "challenge: two constructors and two destructors")
check("Parent 1: PLUG_1.0" in run("readelf", "-V", "out/plugin"), "challenge: PLUG_2.0 has parent PLUG_1.0")
imps = run("nm", "-D", "out/plugin")
check("U sqrt@GLIBC_2.2.5" in imps and "U __printf_chk@GLIBC_2.3.4" in imps, "challenge: imports sqrt and __printf_chk")
key = run("nm", "out/plugin_key")
load = int(re.search(r"([0-9a-f]+) t plug_load", key).group(1), 16)
init = p.va_to_off(dyn["INIT_ARRAY"])
import struct  # noqa: E402
rel = {r["offset"]: r["addend"] for r in p.relocs() if r["type"] == "R_X86_64_RELATIVE"}
check(sorted(rel[dyn["INIT_ARRAY"] + 8 * i] for i in range(2)) == sorted([0x1130, load]) and load == 0x11ce, "challenge: the INIT_ARRAY entries are frame_dummy (0x1130) and plug_load (0x11ce)")
check(" apply" not in imps and "t apply" in key and "apply" not in run("nm", "-D", "out/plugin_key"), "challenge: apply is local in the key and absent from the dynamic table")
# doc
sys.path.insert(0, HERE)
import importlib.util  # noqa: E402
spec = importlib.util.spec_from_file_location("doc2", os.path.join(HERE, "doc2-dynsym-count.py"))
doc2 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(doc2)
for f in ("out/libgreet.so", "out/elfdemo", "out/plugin", "out/curl"):
    n = len(elfparse.Elf(f).dynsyms())
    sections = [s for s in elfparse.Elf(f).sections if s["type"] == "DYNSYM"][0]["size"] // 24
    check(doc2.count(f) == n == sections, f"doc2: {f}: the GNU hash walk, elfparse and the section table all say {n} dynamic symbols")
o = run("readelf", "-sW", "out/libgreet.o")
check("GLOBAL HIDDEN" in o and "LOCAL  DEFAULT" in run("readelf", "-sW", "out/libgreet.so"), "doc1: hidden becomes local")
check(re.search(r"#define\s+DF_1_PIE\s+0x08000000", open("/usr/include/elf.h").read()) is not None, "doc3: DF_1_PIE is 0x08000000 in elf.h")

print("FAIL" if bad else "pass")
sys.exit(1 if bad else 0)
