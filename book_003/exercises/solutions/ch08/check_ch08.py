#!/usr/bin/env python3
"""check_ch08.py - re-derive the Chapter 8 solutions (run `make` in book_003/chapters/08-executable-loading first)."""
import os
import re
import resource
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "08-executable-loading")
os.chdir(CH)
ELOAD = "zig-out/bin/eload"
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def nocore():
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))


def run(*cmd, env=None, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=300, preexec_fn=nocore, env=env, **k)
    return r.returncode, r.stdout + r.stderr


# ex1
rc, out = run(ELOAD, "--plan", "zig-out/bin/hello_raw")
check("0  R--  address 0x00400000" in out and "pages 0x400000-0x401000" in out and "1  R-X  address 0x004011fc" in out and "pages 0x401000-0x402000" in out,
      "ex1: two segments, R at 0x400000 and R-X at 0x4011fc, one page each")
ans = open(os.path.join(HERE, "ex1-answer.md")).read()
check("0x1fc" in ans and "0x4011fc" in ans and "read-only" in ans, "ex1: the answer file says so")

if shutil.which("gdb"):
    _, g = run("gdb", "-batch", "-ex", "break *0x4011fc", "-ex", "run", "-ex", "x/4xb 0x401000", "zig-out/bin/hello_raw")
    check("0x7f\t0x45\t0x4c\t0x46" in g, "ex1: under the kernel the page at 0x401000 holds the ELF magic (file bytes 0..0x1fb mapped again)")

# ex2
env = dict(os.environ, LAB_ONE="1", LAB_TWO="two")
_, direct = run("zig-out/bin/showstack", "a", "b c", env=env)
_, loaded = run(ELOAD, "zig-out/bin/showstack", "a", "b c", env=env)
dl, ll = direct.splitlines(), loaded.splitlines()
diff = [l for l in dl if l not in ll]
check(len(dl) == len(ll) and len(diff) == 1 and diff[0].startswith("auxiliary vector types present:"), "ex2: only the list of auxiliary types differs")
kt = set(map(int, diff[0].split(":")[1].split())) if diff else set()
lt = set(map(int, [l for l in ll if l.startswith("auxiliary vector types present:")][0].split(":")[1].split()))
check(lt <= kt and {27, 28} <= (kt - lt) or lt == kt, "ex2: the loader's types are a subset of the kernel's; on a kernel with rseq the difference is 27 and 28")

# ex3: the twelve refusals and the thirteenth
expected = {
    "empty": "shorter than an ELF header", "not-elf": "not an ELF file", "32-bit": "not a 64-bit ELF file", "big-endian": "not little-endian",
    "arm": "not x86-64", "object-file": "neither ET_EXEC nor ET_DYN", "truncated": "reads past the end of the file",
    "low-address": "below 0x10000", "unaligned": "differ modulo the page size", "shared-page": "share a page",
    "entry-in-data": "not inside an executable segment", "no-interpreter": "cannot open the interpreter"}
for name, text in expected.items():
    rc, out = run(ELOAD, "out/bad/" + name)
    check(text in out and rc == (3 if name == "no-interpreter" else 2), f"ex3: {name} is refused ({text})")
with tempfile.TemporaryDirectory() as t:
    p = os.path.join(t, "mem-smaller")
    run(sys.executable, "-I", os.path.join(HERE, "ex3-mkmem.py"), p)
    rc, out = run(ELOAD, p)
    check(rc == 2 and "memory size is smaller than its file size" in out, "ex3: the thirteenth file is refused with MemSmallerThanFile")


# ex4: where do the glibc guests crash?
def crash_function(args, binary):
    r = subprocess.run(["gdb", "-batch", "-ex", "run", "-ex", 'printf "PC=%lx\\n", $pc', "--args", ELOAD] + args, capture_output=True, text=True, timeout=300, preexec_fn=nocore)
    m = re.search(r"PC=([0-9a-f]+)", r.stdout)
    if not m:
        return None
    pc = int(m.group(1), 16)
    best = None
    for line in subprocess.run(["nm", "-n", binary], capture_output=True, text=True).stdout.splitlines():
        f = line.split()
        if len(f) == 3 and f[1] in "tTwW" and int(f[0], 16) <= pc:
            best = f[2]
    return best


if shutil.which("gdb"):
    check(crash_function(["--drop", "5", "out/hello_static"], "out/hello_static") == "_dl_allocate_tls_init", "ex4: without AT_PHNUM the static glibc program faults in _dl_allocate_tls_init")
    check(crash_function(["--drop", "25", "out/hello_static"], "out/hello_static") == "__libc_start_main_impl", "ex4: without AT_RANDOM it faults in __libc_start_main_impl")
else:
    print("skip  ex4: gdb is not installed")

# ex5: build a variant without the signal reset
with tempfile.TemporaryDirectory() as t:
    shutil.copytree("src", os.path.join(t, "src"))
    m = os.path.join(t, "src", "main.zig")
    text = open(m).read()
    assert "    loader.reset_signals_like_exec();\n" in text
    open(m, "w").write(text.replace("    loader.reset_signals_like_exec();\n", ""))
    r = subprocess.run(["zig", "build-exe", "src/main.zig", "-femit-bin=eload_noreset", "-fPIE"], cwd=t, capture_output=True, text=True, timeout=600)
    check(r.returncode == 0, "ex5: the variant without the signal reset builds")
    if shutil.which("gdb") and r.returncode == 0:
        _, out = run(os.path.join(t, "eload_noreset"), "/usr/bin/gdb", "--version")
        check("Found custom handler for signal" in out, "ex5: without the reset, gdb warns about inherited signal handlers")
        _, out = run(ELOAD, "/usr/bin/gdb", "--version")
        check("Found custom handler" not in out and "GNU gdb" in out, "ex5: with the reset, gdb does not")

# the descriptors: without the two close calls, ls sees the program's file and the interpreter's
with tempfile.TemporaryDirectory() as t:
    shutil.copytree("src", os.path.join(t, "src"))
    m = os.path.join(t, "src", "main.zig")
    text = open(m).read()
    text = text.replace("    _ = linux.close(fd);\n", "").replace("    if (interp_fd >= 0) _ = linux.close(interp_fd);\n", "")
    open(m, "w").write(text)
    r = subprocess.run(["zig", "build-exe", "src/main.zig", "-femit-bin=eload_nofd", "-fPIE"], cwd=t, capture_output=True, text=True, timeout=600)
    if r.returncode == 0:
        _, out = run(os.path.join(t, "eload_nofd"), "/usr/bin/ls", "/proc/self/fd")
        check(out.split() == ["0", "1", "2", "3", "4", "5"], "control: without the close calls ls sees descriptors 3 (program) and 4 (interpreter) besides its own")
    _, out = run(ELOAD, "/usr/bin/ls", "/proc/self/fd")
    check(out.split() == ["0", "1", "2", "3"], "control: with them it sees only its own directory descriptor")

# challenge: the patch maps the file
with tempfile.TemporaryDirectory() as t:
    shutil.copytree("src", os.path.join(t, "src"))
    r = subprocess.run(["patch", "-p1", "-i", os.path.join(HERE, "challenge-mmap.patch")], cwd=t, capture_output=True, text=True)
    check(r.returncode == 0, "challenge: the patch applies to src/loader.zig")
    r = subprocess.run(["zig", "build-exe", "src/main.zig", "-femit-bin=eload_mmap", "-fPIE"], cwd=t, capture_output=True, text=True, timeout=600)
    check(r.returncode == 0, "challenge: the patched loader builds")
    if r.returncode == 0:
        v = os.path.join(t, "eload_mmap")
        _, out = run(v, "/bin/cat", "/proc/self/maps")
        cat = os.path.realpath("/bin/cat")
        check(cat in out and re.search(r"r-xp 0000[0-9a-f]+ \S+ \d+\s+" + re.escape(cat), out) is not None, "challenge: the maps listing shows the program's own file with a real offset")
        for g, want in (("zig-out/bin/hello_raw", "nobody linked"), ("zig-out/bin/zigstd", "Zig standard library"), ("out/hello_static", "glibc"),
                        ("out/hello_dyn", "glibc"), ("out/hello_dyn_nopie", "glibc")):
            rc, out = run(v, g, "x")
            check(want in out, f"challenge: {g} still runs under the mapping loader")
        rc, out = run(v, "/usr/bin/python3", "-c", "print(6*7)")
        check(out.strip() == "42", "challenge: python3 runs too")

# doc
_, out = run(ELOAD, "out/hello_dyn", env=dict(os.environ, LD_SHOW_AUXV="1"))
check(re.search(r"AT_SECURE:\s+0", out) is not None and re.search(r"AT_BASE:\s+0x200000000000", out) is not None, "doc: LD_SHOW_AUXV shows AT_SECURE 0 and our AT_BASE")
_, out = run(ELOAD, "zig-out/bin/showstack")
check(" 23 " in out.split("auxiliary vector types present:")[1].splitlines()[0] + " ", "doc: type 23 (AT_SECURE) is present in the vector eload builds")
ans = open(os.path.join(HERE, "doc-answers.md")).read()
check("LD_PRELOAD" in ans and "AT_SECURE: 0" in ans, "doc: the answer file")

# controls the loader must pass: the guest's exit status and signal are those of a direct run
rc_direct, _ = run("zig-out/bin/hello_raw")
rc_load, _ = run(ELOAD, "zig-out/bin/hello_raw")
check(rc_direct == 7 and rc_load == 7, "control: exit status 7 under the loader, as when run directly")
rc_d, _ = run("zig-out/bin/perms", "write")
rc_l, _ = run(ELOAD, "zig-out/bin/perms", "write")
check(rc_d == -signal.SIGSEGV and rc_l == -signal.SIGSEGV, "control: writing into code dies with SIGSEGV directly and under the loader")
_, out = run(ELOAD, "/bin/cat", "/proc/self/comm")
check(out.strip() == "eload", "control: the process name stays eload (the difference of section 8.8)")

print("ch08: %d failed" % bad if bad else "ch08: all checks passed")
sys.exit(1 if bad else 0)
