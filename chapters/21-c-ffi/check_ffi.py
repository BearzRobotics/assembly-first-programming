#!/usr/bin/env python3
"""check_ffi.py: tests for Chapter 21. Every program shown in the chapter is built and run, and its output is
compared with what the chapter says.  Optional tools (ltrace, strace, wine) are used when present."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
os.chdir(HERE)
failures = []


def run(cmd, input_bytes=b"", **kw):
    return subprocess.run(cmd, input=input_bytes, capture_output=True, timeout=60, **kw)


def check(ok, what, detail=""):
    if not ok:
        failures.append(what)
        print(f"FAIL: {what} {detail}")


def make(*targets, cwd=HERE):
    p = subprocess.run(["make", "-s", *targets], cwd=cwd, capture_output=True, text=True)
    check(p.returncode == 0, f"make {' '.join(targets)} in {os.path.relpath(cwd, ROOT)}", p.stdout + p.stderr)
    return p


make("all", "misalign_ok", "misalign_bad")


def out(prog, input_bytes=b"", args=()):
    p = run(["./" + prog, *args], input_bytes)
    return p.stdout.decode(), p.returncode


# --- libc from assembly
text, rc = out("hello_puts")
check(text == "Hello from assembly, printed by libc's puts\n" and rc == 0, "hello_puts", text)

text, rc = out("printf_demo")
check(text == "Mira is level 3, with 2750 experience points\naverage ability score: 12.50\n", "printf_demo", text)

text, rc = out("printf_many")
check(text == "1 2 3 4 5 6 7\n", "printf_many: arguments beyond six go on the stack", text)

text, rc = out("printf_noal")
check(text != "average ability score: 12.50\n" and text.startswith("average ability score: ") and rc == 0,
      "printf with al = 0 and a double argument prints the wrong number, silently", text)

text, rc = out("misalign_ok")
check(text == "1.500000\n" and rc == 0, "aligned printf of a double works", text)
text, rc = out("misalign_bad")
check(rc == -11, "misaligned printf of a double crashes with SIGSEGV", f"rc={rc}")

text, rc = out("args", args=["a", "b c"])
check(text == "argument 0 is ./args\nargument 1 is a\nargument 2 is b c\n", "args", text)

text, rc = out("readname", b"Zoe\n")
check(text == "Name: Hello, Zoe! Your name has 3 characters.\n" and rc == 0, "readname", text)
text, rc = out("readname", b"nonewline")
check(text == "Name: Hello, nonewline! Your name has 9 characters.\n", "readname without newline", text)
text, rc = out("readname", b"")
check(text == "Name: no input\n" and rc == 1, "readname at end of input", f"{text!r} {rc}")
text, rc = out("readname", b"x" * 100 + b"\n")
check("Your name has 63 characters." in text, "readname truncates a long line at the buffer size", text)

text, rc = out("scan_demo")
check(text == "sscanf matched 3 items: 3 dice, 6 sides, bonus 2\n", "scan_demo", text)

text, rc = out("timefmt")
check(text == "tm: year field 101, month field 8, day 9, weekday 0, day of year 251\n"
      "strftime: Sunday, 09 September 2001, 01:46:40 (35 bytes)\n", "timefmt", text)
expected = subprocess.run(["date", "-u", "-d", "@1000000000", "+%A, %d %B %Y, %H:%M:%S"], capture_output=True, text=True).stdout.strip()
check(expected == "Sunday, 09 September 2001, 01:46:40", "date(1) agrees about time_t 1000000000", expected)

text, rc = out("qsort_demo")
check(text == "18 17 14 12 9 8 3 \n-1 \n", "qsort_demo", text)

# struct tm layout, checked against the C compiler's own view of <time.h>
c_src = r'''#include <stdio.h>
#include <stddef.h>
#include <time.h>
int main(void){printf("%zu %zu %zu %zu %zu %zu %zu %zu %zu %zu %zu %zu\n",sizeof(struct tm),
offsetof(struct tm,tm_sec),offsetof(struct tm,tm_min),offsetof(struct tm,tm_hour),offsetof(struct tm,tm_mday),
offsetof(struct tm,tm_mon),offsetof(struct tm,tm_year),offsetof(struct tm,tm_wday),offsetof(struct tm,tm_yday),
offsetof(struct tm,tm_isdst),offsetof(struct tm,tm_gmtoff),offsetof(struct tm,tm_zone));}'''
with tempfile.TemporaryDirectory() as d:
    exe = os.path.join(d, "tmoff")
    subprocess.run(["gcc", "-x", "c", "-", "-o", exe], input=c_src.encode(), check=True)
    offsets = subprocess.run([exe], capture_output=True, text=True).stdout.split()
src = open("timefmt.asm").read()
want = [int(re.search(rf"\.equ {n}, +(\d+)", src).group(1)) for n in
        ["TM_SIZE", "TM_SEC", "TM_MIN", "TM_HOUR", "TM_MDAY", "TM_MON", "TM_YEAR", "TM_WDAY", "TM_YDAY", "TM_ISDST", "TM_GMTOFF", "TM_ZONE"]]
check([int(x) for x in offsets] == want, "struct tm offsets in timefmt.asm match <time.h>", f"{offsets} vs {want}")

# --- the C library's buffering, seen with strace
if os.path.exists("fileio.out"):
    os.remove("fileio.out")
text, rc = out("fileio")
check(rc == 0 and open("fileio.out").read() == "line 1\nline 2\nline 3\n", "fileio writes three lines")
if shutil.which("strace"):
    p = run(["strace", "-e", "trace=write", "./fileio"], b"")
    writes = [l for l in p.stderr.decode().splitlines() if l.startswith("write(3")]
    check(len(writes) == 1 and writes[0].endswith("= 21"), "three fprintf calls make ONE write system call of 21 bytes", str(writes))
if shutil.which("strace"):
    p = run(["strace", "-e", "trace=write", "./printf_demo"], b"")
    writes = [l for l in p.stderr.decode().splitlines() if l.startswith("write(1")]
    check(len(writes) == 1 and writes[0].endswith("= 74"), "stdout on a pipe: two printf calls, ONE write of 74 bytes", str(writes))
    if shutil.which("script"):
        trace = os.path.join(tempfile.gettempdir(), "ffi_tty_trace.txt")
        subprocess.run(["script", "-qc", f"strace -o {trace} -e trace=write ./printf_demo", "/dev/null"], capture_output=True, input=b"", timeout=60)
        tw = [l for l in open(trace).read().splitlines() if l.startswith("write(1")]
        os.remove(trace)
        check(len(tw) == 2 and tw[0].endswith("= 45") and tw[1].endswith("= 29"), "stdout on a terminal: line buffered, TWO writes (45 and 29 bytes)", str(tw))
if shutil.which("ltrace"):
    p = run(["ltrace", "./printf_demo"], b"")
    check("= 45" in p.stderr.decode() and "12.500000) = 29" in p.stderr.decode(), "ltrace decodes printf's arguments, double included", p.stderr.decode())
    p = run(["ltrace", "./hello_puts"], b"")
    err = p.stderr.decode()
    check(re.search(r'puts\("Hello from assembly, printed by "\.\.\.\)\s+= 44', err) is not None, "ltrace sees puts()", err)
    p = run(["ltrace", "./fileio"], b"")
    err = p.stderr.decode()
    check(err.count("fprintf(") == 3 and "fclose(" in err, "ltrace sees fprintf x3 and fclose", err)
if shutil.which("strace"):
    p = run(["strace", "./hello_puts"], b"")
    check(re.search(r"write\(1, \"Hello from assembly.*= 44", p.stderr.decode()) is not None, "strace sees write(1, ...) = 44 under puts")
if os.path.exists("fileio.out"):
    os.remove("fileio.out")

# --- facts about the executable
p = run(["readelf", "-h", "hello_puts"]).stdout.decode()
entry = int(re.search(r"Entry point address:\s+(0x[0-9a-f]+)", p).group(1), 16)
nm = run(["nm", "hello_puts"]).stdout.decode()
addr = {m.group(2): int(m.group(1), 16) for m in re.finditer(r"^([0-9a-f]+) T (\S+)$", nm, re.M)}
check(entry == addr["_start"] and addr["_start"] != addr["main"], "the entry point is the C runtime's _start, not main")
rel = run(["readelf", "-r", "readname"]).stdout.decode()
check("R_X86_64_GLOB_DAT" in rel and "stdin@" in rel, "readname reaches stdin through the GOT (GLOB_DAT relocation)", rel)
check("U puts@" in nm, "nm shows puts as undefined (from the shared library)")
check("Shared library: [libc.so.6]" in run(["readelf", "-d", "hello_puts"]).stdout.decode(), "libc.so.6 is NEEDED")
dis = run(["objdump", "-d", "-M", "intel", "hello_puts"]).stdout.decode()
start = dis[dis.index("<_start>:"):]
start = start[:start.index("hlt")]
check("pop    rsi" in start and "and    rsp,0xfffffffffffffff0" in start and "<main>" in start and "__libc_start_main" in start,
      "_start pops argc, aligns rsp, passes main to __libc_start_main")

# --- the bonus: listing and map
p = make("listing")
check("# encoding: [0x55]" in p.stdout and "# encoding: [0x48,0x89,0xe5]" in p.stdout and "fixup A - offset: 1, value: puts@PLT" in p.stdout,
      "llvm-mc --show-encoding listing", p.stdout)
p = make("map")
check(re.search(r"\.text\s+0x[0-9a-f]+\s+0x14 hello_puts\.o", p.stdout) is not None, "linker map shows main's 0x14 = 20 bytes", p.stdout)
for f in ("hello_puts.map",):
    if os.path.exists(f):
        os.remove(f)
# --- C calls assembly
text, rc = out("use_mathlib")
check(text == "sum_ints      = 81\nclamp(25,3,18) = 18, clamp(-4,3,18) = 3, clamp(10,3,18) = 10\n"
      "min_max       = -7 .. 1000000000000\ncount_above(10) = 4\n", "use_mathlib", text)
text, rc = out("test_abi")
check(rc == 0 and "all checks passed" in text and "mask 1 (bit 0 = rbx)" in text, "test_abi (random data, callee-saved registers)", text)

# --- OSE library from C
text, rc = out("ose_from_c")
lines = text.splitlines()
check(lines[:5] == ['parse_uint("1234") = 1234, status 0', 'parse_uint("") = 0, status 1', 'parse_uint("12x4") = 0, status 2',
                    'parse_uint("4294967296") = 0, status 3', 'parse_uint("4294967295") = 4294967295, status 0'], "ose_from_c: parse_uint", text)
check(lines[5] == "written by the assembly write_buf", "ose_from_c: write_buf output order", text)
check(re.fullmatch(r"3d6 twice from the same seed: (\d+) and \1 \(same\)", lines[6]) is not None, "ose_from_c: same seed, same dice", text)
m = re.fullmatch(r"1000 d6 rolls average (\d\.\d\d)", lines[7])
check(m is not None and 3.2 < float(m.group(1)) < 3.8, "ose_from_c: d6 average near 3.5", text)

# --- compiler output
p = make("run", cwd=os.path.join(HERE, "compiler"))
results = [l.split(": ", 1)[1] for l in p.stdout.splitlines() if l.startswith("sum_")]
check(len(results) == 4 and set(results) == {"76 18 3 10"}, "gcc/clang at -O0/-O2 agree", p.stdout)
p = make("sizes", cwd=os.path.join(HERE, "compiler"))
sz = {l.split()[0]: int(l.split()[1]) for l in p.stdout.splitlines()}
check(sz["sum_gcc_O2"] < sz["sum_gcc_O0"] < 100 and sz["sum_clang_O2"] > sz["sum_clang_O0"],
      "gcc -O2 is smaller than -O0; clang -O2 vectorizes and is larger", p.stdout)
make("show", cwd=os.path.join(HERE, "compiler"))
show = subprocess.run(["make", "-s", "show"], cwd=os.path.join(HERE, "compiler"), capture_output=True, text=True).stdout
check("movslq\t(%rdi), %rdx" in show and "movsxd\trdx, DWORD PTR [rdi]" in show and "pcmpgtd" in show,
      "listings contain the instructions the chapter quotes")
make("clean", cwd=os.path.join(HERE, "compiler"))

# --- broken programs and solutions
def broken(name, solution):
    base = os.path.join(ROOT, "debugging", "solutions" if solution else "broken", name)
    make("clean", cwd=base)
    make("all", cwd=base)
    return base

base = broken("21-misaligned-printf", False)
p = run(["./average"], cwd=base)
check(p.returncode == -11 and p.stdout == b"", "21-misaligned-printf crashes and the buffered line is lost", str(p))
p = run(["stdbuf", "-o0", "./average"], cwd=base)
check(p.returncode == -11 and p.stdout == b"Mira: 6 scores\n", "21-misaligned-printf: stdbuf shows the first line", str(p))
if shutil.which("lldb"):
    p = run(["lldb", "-b", "-s", os.path.join(ROOT, "debugging", "solutions", "21-misaligned-printf", "crash.lldb"), "./average"], cwd=base)
    check(b"movaps" in p.stdout and b"SIGSEGV" in p.stdout, "lldb stops at a movaps inside printf", p.stdout.decode()[-600:])
make("clean", cwd=base)
base = broken("21-misaligned-printf", True)
p = run(["./average"], cwd=base)
check(p.returncode == 0 and p.stdout == b"Mira: 6 scores\naverage ability score: 12.50\n", "21-misaligned-printf solution", str(p))
make("clean", cwd=base)

base = broken("21-clobbered-rbx", False)
p = run(["./report"], cwd=base)
check(p.returncode == -11, "21-clobbered-rbx crashes", str(p))
subprocess.run(["clang", "-O0", "-o", "report_O0", "main.c", "count.o"], cwd=base, check=True)
p = run(["./report_O0"], cwd=base)
check(p.returncode == 0 and p.stdout == b"scores above  5: 6\nscores above 10: 4\nscores above 15: 2\n", "21-clobbered-rbx works at -O0 (the bug is hidden)", str(p))
os.remove(os.path.join(base, "report_O0"))
if shutil.which("lldb"):
    p = run(["lldb", "-b", "-s", os.path.join(ROOT, "debugging", "solutions", "21-clobbered-rbx", "crash.lldb"), "./report"], cwd=base)
    check(b"fault address=0x7" in p.stdout and b"rbx = 0x0000000000000000" in p.stdout, "lldb shows fault address 0x7 with rbx = 0", p.stdout.decode()[-600:])
make("clean", cwd=base)
base = broken("21-clobbered-rbx", True)
p = run(["./report"], cwd=base)
check(p.returncode == 0 and p.stdout == b"scores above  5: 6\nscores above 10: 4\nscores above 15: 2\n", "21-clobbered-rbx solution", str(p))
make("clean", cwd=base)

# --- the Windows project (Wine optional)
wdir = os.path.join(HERE, "windows")
make("clean", cwd=wdir)
if shutil.which("llvm-dlltool"):
    make("all", cwd=wdir)
    exe = os.path.join(wdir, "greet.exe")
    ft = run(["file", exe]).stdout.decode()
    check("PE32+ executable" in ft and "(console)" in ft and "x86-64" in ft, "greet.exe is a 64-bit console PE file", ft)
    imports = run(["llvm-readobj", "--coff-imports", exe]).stdout.decode()
    check(all(f"Symbol: {n}" in imports for n in ("GetStdHandle", "ReadFile", "WriteFile", "ExitProcess")) and "kernel32.dll" in imports,
          "greet.exe imports four functions from kernel32.dll", imports)
    if shutil.which("wine"):
        env = dict(os.environ, WINEDEBUG="-all")
        for given, want in ((b"Zoe\n", b"Name: Hello, Zoe!\r\n"), (b"Ann\r\n", b"Name: Hello, Ann!\r\n"), (b"", b"Name: Hello, !\r\n")):
            p = run(["wine", exe], given, env=env)
            check(p.stdout == want, f"wine greet.exe with {given!r}", repr(p.stdout) + p.stderr.decode()[-300:])
    else:
        print("note: wine not installed; Windows program built but not run")
else:
    print("note: llvm-dlltool not found; Windows project skipped")
make("clean", cwd=wdir)

make("clean")
if failures:
    print(f"{len(failures)} failure(s)")
    sys.exit(1)
print("all Chapter 21 checks passed")
