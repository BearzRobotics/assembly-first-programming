#!/usr/bin/env python3
"""check_ch23.py - re-derive the answers to the Chapter 23 exercises (builds the chapter; uses Wine 10.0 and Ghidra headless)."""
import os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "23-comparing-linux-and-windows-builds"))
GH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "tools", "ghidra.sh"))
PE = os.path.normpath(os.path.join(CH, "..", "22-investigating-windows-applications", "pe.py"))
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(cmd, stdin=None, cwd=CH, timeout=300):
    if cmd and cmd[0] == "wine" and shutil.which("xvfb-run"):    # Wine headless: its windows must not take the focus
        cmd = ["xvfb-run", "-a"] + list(cmd)
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, input=stdin, env=dict(os.environ, WINEDEBUG="-all"), timeout=timeout)
    return p.returncode, p.stdout.decode("latin1"), "".join(l for l in p.stderr.decode("latin1").splitlines(True) if not l.startswith("X connection to"))


def show(binary, func):
    return run(["./show.sh", binary, func])[1]


subprocess.run(["make", "-s", "-C", CH], check=True, capture_output=True)
LC, LG = "out/linux/wcount-clang", "out/linux/wcount-gcc"
WC, WG = "out/windows/wcount-clang.exe", "out/windows/wcount-gcc.exe"

# ---- 22.1: the same answers on both platforms
exp = "wcount ({}): 4 lines, 15 words, 74 bytes, sum cbad3bb8\n"
check(run([LC, "samples/sample.txt"])[1] == exp.format("linux"), "22.1: Linux build output")
for w in (WC, WG):
    check(run(["wine", w, "samples/sample.txt"])[1].replace("\r", "") == exp.format("windows"), f"22.1: {w} output under Wine")

# ---- ex1: the table
sz = lambda f: os.path.getsize(os.path.join(CH, f))
check(sz(LC) == 16552 and sz(WC) == 240128, "ex1: file sizes 16552 and 240128")
rh = run(["readelf", "-h", LC])[1]
check("Entry point address:               0x10b0" in rh and "Number of section headers:         31" in rh, "ex1: ELF entry 0x10b0, 31 section headers")
check(run(["readelf", "-lW", LC])[1].count("LOAD") == 4, "ex1: 4 LOAD segments")
ph = run(["python3", PE, "headers", WC])[1]
check("entry rva   0x1420" in ph and "image base  0x140000000" in ph and len(re.findall(r"^section", ph, re.M)) == 16, "ex1: PE entry rva 0x1420, base 0x140000000, 16 sections")
pi = run(["python3", PE, "imports", WC])[1]
check("KERNEL32.dll (16)" in pi and "msvcrt.dll (35)" in pi and len(re.findall(r"^    ", pi, re.M)) == 51, "ex1: imports KERNEL32 16 + msvcrt 35 = 51")
check(len(run(["nm", "-D", "--undefined-only", LC])[1].strip().split("\n")) == 13, "ex1: 13 undefined dynamic symbols on Linux")
check("Shared library: [libc.so.6]" in run(["readelf", "-d", LC])[1], "ex1: NEEDED libc.so.6")

# ---- ex2: nine arguments
tmp = tempfile.mkdtemp()
src = os.path.join(HERE, "ex2-sum9.c")
for target, want in (("x86_64-linux-gnu", ["[rsp + 0x8]", "[rsp + 0x10]", "[rsp + 0x18]"]),
                     ("x86_64-pc-windows-msvc", ["[rsp + 0x38]", "[rsp + 0x40]", "[rsp + 0x48]", "[rsp + 0x50]", "[rsp + 0x58]"])):
    o = os.path.join(tmp, target + ".o")
    subprocess.run(["clang", f"--target={target}", "-O1", "-fno-asynchronous-unwind-tables", "-fcf-protection=none", "-c", "-o", o, src], check=True)
    d = run(["llvm-objdump", "-d", "-M", "intel", "--no-show-raw-insn", o])[1]
    check(all(w in d for w in want), f"ex2: {target}: stack arguments at {', '.join(want)}")
    if "linux" in target:
        check("[rsp + 0x20]" not in d and "[rsp + 0x28]" not in d, "ex2: Linux has no shadow space offsets")

# ---- ex3: missing file and directory
for path in ("nosuch", "samples"):
    for b, pre in ((LC, []), (WC, ["wine"])):
        r, o, e = run(pre + [b, path])
        check(r == 1 and (o + e).replace("\r", "").strip() == f"wcount: cannot read {path}", f"ex3: {b} {path} -> message, exit 1")
st = run(["strace", "-e", "trace=openat,read", LC, "nosuch"])[2]
check('openat(AT_FDCWD, "nosuch", O_RDONLY)    = -1 ENOENT' in st, "ex3: strace shows ENOENT")
st = run(["strace", "-e", "trace=openat,read", LC, "samples"])[2]
check(re.search(r'openat\(AT_FDCWD, "samples", O_RDONLY\)\s+= 3', st) and "EISDIR" in st, "ex3: directory: open succeeds, read fails with EISDIR")

# ---- ex4: the seam
fl = run([GH, WC, "functions"], timeout=400)[1]
sizes = {m.group(2): int(m.group(1)) for m in re.finditer(r"^\w+\s+(\d+) (count_text|main|plat_read_file|plat_name|plat_binary_stdout)$", fl, re.M)}
check(sizes == {"count_text": 120, "main": 366, "plat_read_file": 230, "plat_name": 8, "plat_binary_stdout": 42}, f"ex4: Ghidra function sizes {sizes}")
lin = {f: sorted(set(re.findall(r"<(\w+)@plt>", show(LC, f)))) for f in ("count_text", "plat_name", "plat_read_file", "plat_binary_stdout", "main")}
win = {f: sorted(set(re.findall(r"<__imp_(\w+)>", show(WC, f)))) for f in ("count_text", "plat_name", "plat_read_file", "plat_binary_stdout", "main")}
check(lin["count_text"] == [] and lin["plat_name"] == [] and lin["plat_binary_stdout"] == [] and lin["plat_read_file"] == ["close", "open", "read"], f"ex4: Linux seam {lin}")
check(win["count_text"] == [] and win["plat_name"] == [] and win["plat_read_file"] == ["CreateFileA", "ReadFile"]
      and win["plat_binary_stdout"] == ["__acrt_iob_func", "_fileno", "_setmode"], f"ex4: Windows seam {win}")
check(sorted(lin["main"]) == ["fprintf", "fwrite", "printf", "strcmp"], "ex4: main calls only libc on Linux")

# ---- ex5: compiler or platform
counts = {b: len([l for l in show(b, "count_text").split("\n") if l.strip()]) for b in (LC, LG, WC, WG)}
check(list(counts.values()) == [37, 45, 42, 46], f"ex5: instruction counts {list(counts.values())}")
ind = lambda b: len(re.findall(r"^jmp\s+r[a-z0-9]+$", show(b, "count_text"), re.M))
bt = lambda b: len(re.findall(r"^bt\s", show(b, "count_text"), re.M))
check(ind(LC) == 1 and ind(WC) == 1 and ind(LG) == 0 and ind(WG) == 0, "ex5: clang uses an indirect jump (table), gcc does not")
check(bt(LG) == 1 and bt(WG) == 1 and bt(LC) == 0 and bt(WC) == 0 and "0x800013" in show(LG, "count_text"), "ex5: gcc uses a bit test with mask 0x800013")
check([show(b, "count_text").count("endbr64") for b in (LC, LG, WC, WG)] == [0, 1, 0, 0], "ex5: endbr64 only in the Linux gcc build")
check(all("0x1000193" in show(b, "count_text") and "0x811c9dc5" in show(b, "count_text") for b in (LC, LG, WC, WG)), "ex5: FNV constants in all four")
check("inc\tqword ptr [rdx]" in show(LC, "count_text") and "inc\tdword ptr [r8]" in show(WC, "count_text"), "ex5: 64-bit counters on Linux, 32-bit on Windows")
check("push\trsi" in show(WC, "count_text") and "push\trsi" not in show(LC, "count_text"), "ex5: rsi and rdi pushed on Windows only")

# ---- ex6: line endings (a script of its own)
r = subprocess.run([sys.executable, "-I", os.path.join(HERE, "ex6_lineendings.py")], capture_output=True, text=True)
sys.stdout.write(r.stdout)
check(r.returncode == 0, "ex6: ex6_lineendings.py")

# ---- challenge: tally
for data, lw, ww in ((b"ab\r\ncd\x1a\nef\n", "11 bytes, sum 666", "5 bytes, sum 404"), (b"ab\r\ncd\ne\n", "9 bytes, sum 538", "8 bytes, sum 525"),
                     (b"plain\n", "6 bytes, sum 542", "6 bytes, sum 542")):
    l = run(["out/linux/tally"], stdin=data)[1].strip()
    w = run(["wine", "out/windows/tally.exe"], stdin=data)[1].strip()
    check(l == lw and w == ww, f"challenge: {data!r}: Linux {l!r}, Windows {w!r}")
pi = run(["python3", PE, "imports", "out/windows/tally.exe"])[1]
check("_fmode" in pi and "_commode" in pi and "__getmainargs" in pi, "challenge: tally.exe imports _fmode, _commode, __getmainargs")
check("fmode" not in run(["nm", "-D", "out/linux/tally"])[1], "challenge: the Linux build has no such import")

# ---- doc: the rules
d = tmp
open(os.path.join(d, "p.c"), "w").write("""#include <stdint.h>
struct pair { int64_t a, b; };
int64_t f(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, struct pair p) { return a + b + c + d + e + p.a * 2 + p.b * 3; }
""")
subprocess.run(["clang", "--target=x86_64-linux-gnu", "-O1", "-fcf-protection=none", "-fno-asynchronous-unwind-tables", "-c", os.path.join(d, "p.c"), "-o", os.path.join(d, "p.o")], check=True)
dd = run(["llvm-objdump", "-d", "-M", "intel", "--no-show-raw-insn", os.path.join(d, "p.o")])[1]
check("[rsp + 0x8]" in dd and "[rsp + 0x10]" in dd, "doc: a 16-byte struct as the 6th argument is read from the stack on System V")
o = lambda t, fn: run(["./show.sh", f"out/abi-{t}.o", fn])[1]
check("mov\trax, rcx" in o("x86_64-pc-windows-msvc", "make_pair") and "[rcx]" in o("x86_64-pc-windows-msvc", "make_pair"), "doc: make_pair on Windows writes through a hidden pointer in rcx")
check("[rcx + 0x10]" in o("x86_64-pc-windows-msvc", "take_triple") and "[rsp + 0x18]" in o("x86_64-linux-gnu", "take_triple"), "doc: take_triple: by pointer on Windows, on the stack on Linux")

# ---- 22.4 claims in the prose
check(o("x86_64-linux-gnu", "long_bits").startswith("mov\teax, 0x40") and o("x86_64-pc-windows-msvc", "long_bits").startswith("mov\teax, 0x20"), "22.4: long is 64 bits on Linux, 32 on Windows")
check("mov\teax, 0x20" in o("x86_64-linux-gnu", "stats_size") and "mov\teax, 0x10" in o("x86_64-pc-windows-msvc", "stats_size"), "22.4: struct stats_like is 32 bytes on Linux, 16 on Windows")

# ---- the transcripts recorded on Windows 11 (windows/*.txt): always checked; re-recorded and compared when a Windows machine is configured
W = os.path.join(CH, "windows")
rd = lambda n: open(os.path.join(W, n), encoding="utf-8").read()
check("10.0.22631" in rd("ver.txt"), "windows: recorded on Windows 11 23H2, build 10.0.22631")
check(rd("wcount.txt") == (exp.format("windows") + "exit=0\n") * 2, "windows: wcount (clang and gcc builds) = the Wine results of 22.1")
lines = rd("lineend.txt").strip().split("\n")
check(lines[0] == "o-text.bin: 61 bytes, last four: 62 38 0d 0a" and lines[1] == "o-bin.bin: 60 bytes, last four: 62 62 38 0a", "windows: text-mode stdout adds the CR (61 vs 60 bytes)")
check(rd("errors.txt") == "wcount: cannot read nosuch\nexit=1\nwcount: cannot read samples\nexit=1\n", "windows: missing file and directory: message, exit 1")
check(rd("createfile.txt").split("\n")[:3] == ["nosuch flags=0x80: INVALID_HANDLE_VALUE, GetLastError=2", "samples flags=0x80: INVALID_HANDLE_VALUE, GetLastError=5",
                                               "samples flags=0x2000080: a handle, GetLastError=0"], "windows: CreateFileA: 2 for a missing file, 5 for a directory, a handle with backup semantics")
check(rd("tally.txt") == "5 bytes, sum 404\n8 bytes, sum 525\n6 bytes, sum 542\n", "windows: tally = the challenge answer (CR LF and Ctrl-Z in text mode)")
ab = rd("abi.txt")
check(ab.startswith("clang version 23.1.5"), "windows: abi.c compiled on the machine by clang 23.1.5")
native = {blk.split("\n")[0].strip(): [l for l in blk.split("\n")[1:] if l.strip()] for blk in ab.split("== ")[1:]}
norm = lambda t: [re.sub(r"0x[0-9a-f]+ <[^>]*>", "T", l) for l in t.strip().split("\n") if l.strip() and not l.startswith("nop")]
for fn in ("sum6", "make_pair", "take_triple", "keep", "long_bits", "stats_size"):
    check(norm("\n".join(native[fn])) == norm(show("out/abi-x86_64-pc-windows-msvc.o", fn)), f"windows: native clang 23 and cross clang 21 agree on {fn}")
check(native["leaf"][0] == "sub\trsp, 0x20" and show("out/abi-x86_64-pc-windows-msvc.o", "leaf").startswith("sub\trsp, 0x28"), "windows: leaf reserves 0x20 natively (clang 23), 0x28 cross (clang 21)")
if os.environ.get("WINSSH") and os.environ.get("WINSCP") and os.environ.get("WINHOST"):
    tmpw = tempfile.mkdtemp()
    r = subprocess.run([sys.executable, "-I", os.path.join(CH, "vm_record.py"), tmpw], capture_output=True, text=True)
    check(r.returncode == 0, "windows: vm_record.py ran against the configured machine")
    for f in sorted(os.listdir(W)):
        check(rd(f) == open(os.path.join(tmpw, f), encoding="utf-8").read(), f"windows: re-recorded {f} is identical")
else:
    print("skip  windows: no Windows machine configured (WINSSH, WINSCP, WINHOST): the recorded transcripts were checked")
print("failures:", bad)
sys.exit(1 if bad else 0)
