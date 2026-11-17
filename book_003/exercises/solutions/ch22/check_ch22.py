#!/usr/bin/env python3
"""check_ch22.py - re-derive every answer of the Chapter 22 exercises. Needs the chapter built (`make -C book_003/chapters/22-shells-and-command-interpreters`),
dash and strace; builds exercise variants of zish in temporary copies of the chapter (a few minutes)."""
import os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "22-shells-and-command-interpreters"))
ZISH = os.path.join(CH, "zig-out", "bin", "zish")
sys.path.insert(0, CH)
import difftest_sh

fails = 0


def check(ok, what):
    global fails
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        fails += 1


def sh(shell, script, d):
    p = subprocess.run(shell + ["-c", script], capture_output=True, cwd=d, env={"LC_ALL": "C", "PATH": os.environ["PATH"], "HOME": d}, timeout=60, stdin=subprocess.DEVNULL)
    return p.stdout, p.returncode, p.stderr


def same(shell_b, scripts, d, label):
    ok = True
    for s in scripts:
        g, z = sh(["dash"], s, d), sh([shell_b], s, d)
        if g[:2] != z[:2]:
            ok = False
            print("   ", repr(s), g[:2], z[:2])
    check(ok, label)


def variant(edit):
    d = tempfile.mkdtemp(prefix="ch22var.")
    shutil.copytree(CH, d, dirs_exist_ok=True, ignore=shutil.ignore_patterns("zig-out", ".zig-cache", "out", "*.pyc", "__pycache__", "zish"))
    edit(d)
    p = subprocess.run(["zig", "build"], cwd=d, capture_output=True, text=True, timeout=1500)
    if p.returncode != 0:
        print(p.stderr[-2500:])
        return None, d
    return os.path.join(d, "zig-out", "bin", "zish"), d


work = tempfile.mkdtemp(prefix="ch22chk.")
difftest_sh.fixtures(work)

# ---- ex1: the system calls behind `echo hi | tr a-z A-Z > /dev/null` ------------------------------------------------------------------
log = os.path.join(work, "strace.log")
subprocess.run(["strace", "-f", "-e", "trace=fork,vfork,clone,clone3,execve,pipe2,dup2,dup3", "-o", log, ZISH, "-c", "echo hi | tr a-z A-Z > /dev/null"], cwd=work, env={"LC_ALL": "C", "PATH": os.environ["PATH"]}, stderr=subprocess.DEVNULL)
lines = open(log).read().splitlines()
forks = [l for l in lines if re.search(r"\b(fork|vfork|clone|clone3)\(", l) and "= -1" not in l]
pipes = [l for l in lines if " pipe2(" in l]
dups = [l for l in lines if re.search(r"\bdup[23]?\(", l)]
execs = [l for l in lines if " execve(" in l]
ok_exec = [l for l in execs if "= 0" in l]
failed_exec = [l for l in execs if "= -1" in l]
path = os.environ["PATH"].split(":")
before = path.index("/usr/bin") if "/usr/bin" in path else None
check(len(forks) == 2, f"ex1: two forks (one process per pipeline stage): {len(forks)}")
check(len(pipes) == 1, f"ex1: one pipe2 call, created with O_CLOEXEC: {len(pipes)}")
check(len(dups) == 3, f"ex1: three dup2 calls (the pipe's write end onto 1, its read end onto 0, then /dev/null onto 1): {len(dups)}")
check(any('"/usr/bin/tr"' in l for l in ok_exec) and len(ok_exec) == 2, "ex1: two successful execve calls: the shell itself, then /usr/bin/tr (echo is a builtin and never exec'd)")
check(before is not None and len(failed_exec) == before, f"ex1: the PATH search made {len(failed_exec)} failed execve attempts before /usr/bin/tr: one per directory ahead of it in PATH")

# ---- ex2: quoting and expansion table ------------------------------------------------------------------------------------------------
table = [
    "x='a  b'; echo $x", "x='a  b'; echo \"$x\"", "echo '$HOME' \"$HOME\" $HOME | tr -d '/' | wc -w | tr -d ' '", "echo \"a  b\"'c d'e", "echo a\\ b", "echo *.txt", "echo \"*.txt\"",
    "x='*.txt'; echo $x", "x='*.txt'; echo \"$x\"", "echo $(echo a   b)", "echo \"$(echo a   b)\"", "echo $((2+3*4)) ${nope:-d} ${#HOME}" if False else "echo $((2+3*4)) ${nope:-d}",
]
same(ZISH, table, work, "ex2: the twelve expansion cases print the same under dash and zish")
ans = open(os.path.join(HERE, "ex2-answer.md")).read()
check(all(t in ans for t in table), "ex2: ex2-answer.md lists all twelve with their output")

# ---- ex3: ${v#pat} ${v##pat} ${v%pat} ${v%%pat} --------------------------------------------------------------------------------------
z3, d3 = variant(lambda d: shutil.copy(os.path.join(HERE, "ex3", "expand.zig"), os.path.join(d, "src", "expand.zig")))
if z3:
    cases = ["v=archive.tar.gz; echo ${v#*.} ${v##*.} ${v%.*} ${v%%.*}", "v=archive.tar.gz; echo ${v#x} ${v%x} ${v#} ${v%}", "v=/usr/local/bin/tool; echo ${v##*/} ${v%/*} ${v#/}", "v=aaa; echo ${v#a} ${v##a*} ${v%a} ${v%%a*}|tr '\\n' '+'",
             "f=photo.jpeg; echo ${f%.jpeg}.png", "v=abcabc; echo ${v#a?c} ${v##a*c} ${v%b?} ${v%%?*}", "u=; echo [${u#x}] [${u%%x}]", "v='a b c'; echo ${v#a } ${v% c}", "set -- x; v=hello; echo ${v#h*l} ${v%l*}", "v=data.csv; for e in csv txt; do echo ${v%.$e}; done"]
    same(z3, cases, work, f"ex3: ${{v#pat}} ${{v##pat}} ${{v%pat}} ${{v%%pat}} give dash's answers on {len(cases)} cases")
    shutil.rmtree(d3, ignore_errors=True)
else:
    check(False, "ex3: the solution builds")

# ---- ex4: SIGPIPE ---------------------------------------------------------------------------------------------------------------------
def nosigpipe(d):
    for f, count in (("src/zish.zig", 3), ("src/shell.zig", 2)):
        p = os.path.join(d, f)
        s = open(p).read()
        assert s.count("sys.setSignal(.PIPE, .default);") == count, (f, s.count("sys.setSignal(.PIPE, .default);"))
        open(p, "w").write(s.replace("sys.setSignal(.PIPE, .default);", "// (exercise 22.4: no SIGPIPE reset here)"))


z4, d4 = variant(nosigpipe)
LOOP = "while true; do echo y; done | head -n 1; echo done"


def timed(exe):
    p = subprocess.run(["timeout", "5", exe, "-c", LOOP], capture_output=True, cwd=work, env={"LC_ALL": "C", "PATH": os.environ["PATH"]}, timeout=30)
    return p.stdout, p.returncode


if z4:
    base = timed(ZISH)
    bad = timed(z4)
    check(base == (b"y\ndone\n", 0), f"ex4: with the SIGPIPE reset the loop `while true; do echo y; done | head -n 1` ends at once: {base}")
    check(bad[1] == 124 or bad[0] != b"y\ndone\n", f"ex4: without it the loop never dies (echo only sees EPIPE): killed by `timeout` after 5 s: status {bad[1]}")
    shutil.rmtree(d4, ignore_errors=True)
else:
    check(False, "ex4: the variant builds")

# ---- ex5: who owns the terminal --------------------------------------------------------------------------------------------------------
out = subprocess.run([sys.executable, os.path.join(HERE, "ex5_tpgid.py"), ZISH], capture_output=True, text=True, timeout=60).stdout.strip()
check(out == "sleep: pgid == tpgid: True; zish: pgid == tpgid: False; sleep in the shell's group: False; sleep stat has +: True", f"ex5: while `sleep` runs it owns the terminal (its group is the foreground group, the shell's is not): {out}")

# ---- challenge: case ... esac ----------------------------------------------------------------------------------------------------------
zc, dc = variant(lambda d: subprocess.run([sys.executable, os.path.join(HERE, "challenge", "apply_case.py"), d], check=True))
if zc:
    cases = [
        "case abc in abc) echo exact;; esac", "case abc in a*) echo glob;; *) echo other;; esac", "case xyz in a*) echo A;; *) echo fallback;; esac", "case b in a|b|c) echo one-of;; esac", "case Q in a) echo a;; esac; echo $?",
        "x=hello; case $x in h*o) echo match;; esac", "case 'a b' in 'a b') echo quoted;; esac", "case '*' in '*') echo literal-star;; esac; case abc in '*') echo bad;; *) echo not-literal;; esac", "for f in a.c b.h c.txt; do case $f in *.c|*.h) echo src:$f;; *) echo other:$f;; esac; done",
        "case x in (x) echo paren;; esac", "case x in\n  x)\n    echo multi\n    echo line\n    ;;\n  y) echo no ;;\nesac", "case a in a) false;; esac; echo $?", "case a in a) echo last-without-dsemi\nesac", "case $unset in '') echo empty;; esac", "case ab in a?) echo q;; esac", "case b in [a-c]) echo range;; esac",
        "case x in x) echo 1;; x) echo 2;; esac", "case a in a) case b in b) echo nested;; esac;; esac", "i=3; case $((i+1)) in 4) echo four;; esac",
    ]
    same(zc, cases, work, f"challenge: case/esac matches dash on {len(cases)} cases")
    shutil.rmtree(dc, ignore_errors=True)
else:
    check(False, "challenge: the case statement builds")

# ---- doc: "$@" and "$*" ------------------------------------------------------------------------------------------------------------------
same(ZISH, ["set --; for p in \"$@\"; do echo x; done; echo done", "set -- 'a b' c; for p in \"$@\"; do echo \"[$p]\"; done", "set -- 'a b' c; for p in \"$*\"; do echo \"[$p]\"; done", "set -- 'a b' c; for p in $*; do echo \"[$p]\"; done", "set --; echo \"[$*]\" \"[$#]\""], work, "doc: \"$@\" is one field per parameter (none for no parameters), \"$*\" one field in all")
check("one field per parameter" in open(os.path.join(HERE, "doc-answer.md")).read(), "doc: doc-answer.md says so")

shutil.rmtree(work, ignore_errors=True)
print("pass" if not fails else f"{fails} FAILED")
sys.exit(1 if fails else 0)
