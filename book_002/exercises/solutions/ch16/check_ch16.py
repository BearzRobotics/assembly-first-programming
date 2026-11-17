#!/usr/bin/env python3
"""check_ch16.py: re-derives the answers of the Chapter 16 exercises from the samples and compares them with the solution files.
Needs the chapter built (make -C book_002/chapters/16-linking-and-runtime-resolution)."""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "16-linking-and-runtime-resolution")
fails = 0


def sh(cmd, env=None, cwd=CH):
    e = dict(os.environ, **(env or {}))
    p = subprocess.run(cmd, shell=True, cwd=cwd, env=e, capture_output=True, text=True, timeout=120)
    return (p.stdout + p.stderr).strip()


def check(name, got, want):
    global fails
    if got == want:
        print("pass ", name)
    else:
        fails += 1
        print("FAIL ", name, "\n   got :", repr(got), "\n   want:", repr(want))


def md(name):
    return open(os.path.join(HERE, name)).read()


# ex1
check("ex1: libuser (RUNPATH) is overridden by LD_LIBRARY_PATH", sh("LD_LIBRARY_PATH=out/alt ./out/libuser"), "63")
check("ex1: libuser_old (RPATH) is not", sh("LD_LIBRARY_PATH=out/alt ./out/libuser_old"), "42")
check("ex1: the entries", sh("readelf -d out/libuser out/libuser_old | grep -E 'R(UN)?PATH' | awk '{print $2, $3}'"), "(RUNPATH) Library\n(RPATH) Library")
# ex2
slot = re.search(r"^0*([0-9a-f]+)\s+\S+\s+R_X86_64_JUMP_SLO.*puts", sh("readelf -r out/lazy_now"), re.M).group(1)
check("ex2: lazy_now slot address", slot, "403fe8")
with tempfile.NamedTemporaryFile("w", suffix=".gdb", delete=False) as f:
    f.write("break *main\ncommands\nsilent\nend\nrun\ninfo symbol *(long*)0x%s\nkill\n" % slot)
    path = f.name
out = sh("./gdbb.sh %s out/lazy_now | grep -v '^Breakpoint'" % path)
os.unlink(path)
check("ex2: at main the slot already points into libc", out, "puts in section .text of /usr/lib/x86_64-linux-gnu/libc.so.6")
check("ex2: pie_hello relocation types", sh("readelf -r out/pie_hello | awk '/R_X86/ {print $3}' | sort | uniq -c | tr -s ' ' | tr '\\n' ';'"),
      "5 R_X86_64_GLOB_DAT; 1 R_X86_64_JUMP_SLO; 3 R_X86_64_RELATIVE;")
check("ex2: pie_hello is bind-now", sh("readelf -d out/pie_hello | grep -c 'FLAGS_1.*NOW PIE'"), "1")
# ex3
check("ex3: the shim sees both variables, in order", sh("LD_PRELOAD=./out/libshim_getenv.so ./out/greeter 2>&1 >/dev/null"), 'getenv("GREET_MODE")\ngetenv("GREET_NAME")')
for env, want in [("", "hello world"), ("GREET_MODE=loud", "HELLO, world!"), ("GREET_MODE=quiet", "hello, world"),
                  ("GREET_MODE=other", "hello world"), ("GREET_MODE=loud GREET_NAME=Ada", "HELLO, Ada!")]:
    check("ex3: " + (env or "no variables"), sh("env %s ./out/greeter" % env), want)
# ex4
check("ex4: sizes", sh("stat -c %s out/lazy out/lazy_static | tr '\\n' ' '"), "12480 816880")
check("ex4: IRELATIVE and JUMP_SLOT counts", sh("for f in lazy lazy_static; do readelf -r out/$f | grep -c IRELATIV; readelf -r out/$f | grep -c JUMP_SLO; done | tr '\\n' ' '"), "0 1 22 0")
check("ex4: NEEDED", sh("for f in lazy lazy_static; do readelf -d out/$f 2>/dev/null | grep -c NEEDED; done | tr '\\n' ' '"), "1 0")
check("ex4: nm symbols of the static program", sh("nm out/lazy_static | wc -l"), "1925")
check("ex4: shim on the dynamic program", sh("LD_PRELOAD=./out/libshim_time.so ./out/clock"), "year 1970")
check("ex4: shim on the static program", sh("LD_PRELOAD=./out/libshim_time.so ./out/clock_static"), "year 2026")
# challenge
check("challenge: greet", sh("./out/plughost greet 5"), "16")
check("challenge: shout", sh("./out/plughost shout 5"), "25")
check("challenge: unknown", sh("./out/plughost foo 1"), "no plugin foo")
with tempfile.TemporaryDirectory() as d:
    sh("gcc -O1 -fPIC -shared -o %s/libdouble.so %s/libdouble.c" % (d, HERE))
    check("challenge: the reader's own plugin", sh("PLUG_DIR=%s ./out/plughost double 21" % d), "42")
    open(d + "/nosym.c", "w").write("int other(int x) { return x; }\n")
    sh("gcc -fPIC -shared -o %s/libnosym.so %s/nosym.c" % (d, d))
    check("challenge: a library without the symbol", sh("PLUG_DIR=%s ./out/plughost nosym 1" % d), "plugin nosym has no nosym_apply")
# documentation exercise
check("doc: lazy", sh("python3 ldorder.py out/lazy"), "puts is bound AFTER the loader hands control to the program")
check("doc: LD_BIND_NOW", sh("python3 ldorder.py out/lazy", env={"LD_BIND_NOW": "1"}), "puts is bound BEFORE the loader hands control to the program")
for name, words in [("ex1-answer.md", ["63", "42", "DT_RUNPATH"]), ("ex2-answer.md", ["0x403fe8", "0x401036"]), ("ex4-answer.md", ["12,480", "816,880", "1,925"]),
                    ("challenge-findings.md", ["greet_apply", "PLUG_DIR"]), ("doc-answers.md", ["LD_BIND_NOW"])]:
    for w in words:
        if w not in md(name):
            fails += 1
            print("FAIL ", name, "does not mention", w)
print("pass" if not fails else "FAIL: %d" % fails)
sys.exit(1 if fails else 0)
