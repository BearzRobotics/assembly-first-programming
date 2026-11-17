#!/usr/bin/env python3
"""difftest_sh.py - differential test of zish against dash on the shared subset of the shell language.

  difftest_sh.py [--zish PATH] [--random N] [--seed S] [-v] [--expect-fail]

Each case is a script text. It runs under `dash -c` and `zish -c` in a fresh copy of the same small directory (files a.txt b.txt
list.txt sub/ ...), with LC_ALL=C; the comparison is standard output and exit status (messages on standard error are worded
differently by every shell, so they are not compared). A case may also pipe a script on standard input (`stdin:` prefix)."""
import argparse, os, random, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ZISH = os.path.join(HERE, "zig-out", "bin", "zish")


def fixtures(d):
    w = lambda n, t: open(os.path.join(d, n), "w").write(t)
    w("a.txt", "alpha\nbeta\ngamma\n")
    w("b.txt", "one two\nthree\n")
    w("list.txt", "10\n9\n100\n")
    w(".hidden", "h\n")
    os.mkdir(os.path.join(d, "sub")); w("sub/x.c", "int x;\n"); w("sub/y.c", "int y;\n"); w("sub/z.h", "#define Z\n")
    w("run.sh", "echo script $0 $# $1 $2\nshift\necho $1\nexit 4\n")
    w("lib.sh", "LIBVAR=from-lib\nlibfn_result=ok\n")
    os.chmod(os.path.join(d, "run.sh"), 0o755)


CASES = [
    # words, quoting, escapes
    "echo hello world", "echo   many    spaces", "echo 'single  $x \\n'", 'echo "double  $x \\n \\$ \\\\"', "echo a\\ b", "echo \"it's\"", "echo 'say \"hi\"'",
    "echo a'b'\"c\"d", "echo ''", "echo '' x ''", 'echo ""', "echo a\\\nb", "echo # comment", "echo a #b", "echo a#b",
    # variables and parameter expansion
    "x=1; echo $x ${x} $xy ${x}y", "x='a b'; echo $x; echo \"$x\"; set -- $x; echo $#", "unset v; echo ${v:-def} ${v-def} ${v:+alt} ${v+alt} [${v}]", "v=; echo ${v:-def} ${v-def} ${v:+alt} ${v+alt}",
    "v=val; echo ${v:-def} ${v:+alt} ${#v}", "echo ${u:=assigned} $u", "a=1 b=2; echo $a$b", "x=1 echo hi; echo [$x]", "x=$(echo 5)y; echo $x",
    "echo $?; false; echo $?; true; echo $?", "echo $0 | tr / _ | wc -c | tr -d ' ' | cat >/dev/null; echo ok", "set -- a b c; echo $1 $2 $3 $# $*", "set -- a b c; for p in \"$@\"; do echo \"[$p]\"; done", "set -- 'a b' c; for p in \"$@\"; do echo \"[$p]\"; done; for p in $@; do echo \"<$p>\"; done",
    "set -- a b c d; shift 2; echo $1 $#", "x=a:b; echo ${x}", "echo $((1+2)) $((2*3+4)) $((10/3)) $((10%3)) $((-5+2)) $(( (1+2)*3 ))", "x=4; echo $((x*x)) $((x+1))", "echo $((3>2)) $((3<2)) $((3==3)) $((3!=3))",
    "echo ~ | tr -d '\\n' | wc -c | tr -d ' ' >/dev/null; echo ok", "HOME=/tmp/h; echo ~ ~/x", "echo \\~", "echo '~'",
    # field splitting and globbing
    "x='a   b  c'; for w in $x; do echo \"[$w]\"; done", "x=' lead trail '; for w in $x; do echo \"[$w]\"; done; for w in \"$x\"; do echo \"[$w]\"; done", "echo *.txt", "echo *", "echo .*", "echo sub/*", "echo sub/*.c", "echo */*.c", "echo [ab].txt", "echo ?.txt", "echo [!a].txt",
    "echo nomatch*", "echo '*.txt'", "echo \"*.txt\"", "echo \\*.txt", "x='*.txt'; echo $x; echo \"$x\"", "echo sub/[xy].c", "echo s*b/*.h", "cd sub; echo *; cd ..; echo *.c", "echo ./*.txt", "echo a.txt b.txt | tr ' ' '\\n'",
    # command substitution
    "echo $(echo a b)", "echo \"$(echo a   b)\"", "x=$(printf 'l1\\nl2\\n'); echo \"$x\"", "echo `echo bt`", "echo $(echo $(echo nested))", "echo $(false); echo $?", "x=$(exit 3); echo $?", "echo \"[$(printf '\\n\\n')]\"", "echo $(cat a.txt)", "for w in $(cat a.txt); do echo \"<$w>\"; done", "echo \"$(echo 'q  u')\" 'x'", "echo $(echo ')')", "echo $(echo \"(\")",
    # lists, and/or, negation
    "true && echo yes", "false && echo yes", "false || echo no", "true || echo no", "false || false || echo last", "true && false || echo mid", "true && true && echo end", "echo a; echo b; echo c", "echo a;echo b", "! false && echo negated", "! true; echo $?", "! true || echo or", "true; false; echo $?", "false && true; echo $?",
    "false; true && echo $?", "echo one\necho two", "echo a &&\necho b", "false ||\necho c",
    # pipelines
    "echo hi | cat", "echo hi | cat | cat | tr a-z A-Z", "cat a.txt | sort -r | head -2", "printf 'b\\na\\n' | sort | tr '\\n' ' '; echo", "false | true; echo $?", "true | false; echo $?", "! true | false; echo $?", "echo x | { read v; echo got $v; }", "echo a b c | { read x y; echo $y; echo $x; }", "yes | head -3", "seq 1 5 | tail -2", "echo a | (cat; echo sub)", "cat a.txt | while read l; do echo \"<$l>\"; done",
    "echo a | cat | wc -l | tr -d ' '", "printf 'x\\ny\\n' | wc -l | tr -d ' '",
    # redirections
    "echo a > o.txt; cat o.txt", "echo a > o.txt; echo b >> o.txt; cat o.txt", "echo a >o.txt; echo b >o.txt; cat o.txt", "cat < a.txt", "cat <a.txt | head -1", "echo e 1>&2", "echo e 2>&1 1>/dev/null", "ls nosuch 2>/dev/null; echo $?", "ls nosuch 2>&1 | wc -l | tr -d ' '", "ls nosuch 2>o.txt; wc -l < o.txt | tr -d ' '", "{ echo a; echo b; } > o.txt; cat o.txt", "(echo a; echo b) > o.txt; wc -l < o.txt | tr -d ' '",
    "echo a > /dev/null; echo $?", "echo a > /nonexistent/x; echo $?", "cat < nosuch; echo $?", "exec 2>&1; echo ok", "echo x > o.txt 2>&1; cat o.txt", "echo hi 3>&1 >&2 2>&3 | cat", "cat a.txt > o.txt < b.txt; cat o.txt", "echo a >&2 2>/dev/null; echo b", "echo out 1>&2 | cat; echo $?", "{ echo e >&2; echo o; } 2>&1 | sort", "while read l; do echo \"<$l>\"; done < a.txt", "for f in a.txt b.txt; do wc -l < $f | tr -d ' '; done > o.txt; cat o.txt", "echo 1 > 'sp ace.txt'; cat 'sp ace.txt'",
    "x=o.txt; echo hi > $x; cat $x", "echo hi >&-; echo $?", "echo a > o.txt; echo b > o.txt >> o.txt; cat o.txt",
    # control flow
    "if true; then echo t; else echo f; fi", "if false; then echo t; else echo f; fi", "if false; then echo 1; elif true; then echo 2; else echo 3; fi", "if false; then echo 1; elif false; then echo 2; else echo 3; fi", "if false; then echo 1; fi; echo $?", "if true\nthen\n  echo multi\nfi", "if echo cond; then echo body; fi",
    "if ! false; then echo neg; fi", "if true; false; then echo t; else echo f; fi", "if test -f a.txt; then echo exists; fi", "if [ -f nosuch ]; then echo e; else echo ne; fi", "if [ 1 -lt 2 ] && [ 3 -gt 2 ]; then echo both; fi",
    "for i in 1 2 3; do echo $i; done", "for i in a b c; do echo $i; done | tr a-z A-Z", "for i in; do echo never; done; echo $?", "for f in *.txt; do echo $f; done", "for f in sub/*; do echo $f; done", "for i in 1 2; do for j in a b; do echo $i$j; done; done", "for i in 1 2 3; do if [ $i = 2 ]; then continue; fi; echo $i; done", "for i in 1 2 3; do if [ $i = 2 ]; then break; fi; echo $i; done; echo after",
    "for i in 1 2; do for j in a b; do if [ $j = a ]; then continue 2; fi; echo $i$j; done; done", "for i in 1 2 3; do for j in a b; do break 2; done; echo x; done; echo done", "set -- x y; for a; do echo $a; done", "for i in 1 2 3; do echo $i; done; echo $i",
    "i=0; while [ $i -lt 3 ]; do echo $i; i=$((i+1)); done", "i=3; until [ $i -eq 0 ]; do echo $i; i=$((i-1)); done", "while false; do echo never; done; echo $?", "i=0; while true; do i=$((i+1)); if [ $i -gt 3 ]; then break; fi; echo $i; done", "while read l; do echo \"[$l]\"; done < b.txt", "n=0; while read l; do n=$((n+1)); done < a.txt; echo $n",
    "{ echo a; echo b; }", "{ echo a; echo b; } | tr a-z A-Z", "(echo a; echo b)", "x=1; (x=2; echo $x); echo $x", "x=1; { x=2; }; echo $x", "(exit 5); echo $?", "(cd sub; pwd | tr / ' ' | wc -w | tr -d ' '); pwd | tr / ' ' | wc -w | tr -d ' ' >/dev/null; echo ok", "(echo a; false) && echo no || echo yes",
    "cd sub && echo in && ls; cd .. && echo back", "cd nosuch 2>/dev/null; echo $?", "cd sub; cd -; pwd | tr / ' ' | wc -w | tr -d ' ' >/dev/null; echo ok", "cd /; pwd", "cd /usr; cd ..; pwd", "cd sub; echo $PWD | tr / ' ' | wc -w | tr -d ' ' >/dev/null; echo $OLDPWD | wc -c | tr -d ' ' >/dev/null; echo ok",
    # builtins
    "echo -n a; echo b", "echo -n", "echo a\\tb", "echo 'a\\tb'", "echo 'a\\nb'", "echo 'a\\\\b'", "echo 'a\\cb'; echo c", "echo '\\0101'", "echo -e x", "echo -n -n x", ": ; echo $?", "true; echo $?", "false; echo $?",
    "export A=1; sh -c 'echo $A' 2>/dev/null; env | grep -c '^A=1$'", "A=1; env | grep -c '^A='", "export A; A=2; env | grep '^A='", "A=1 env | grep '^A='; echo [$A]", "export A=1; unset A; env | grep -c '^A='", "export A=1 B=2; env | grep -c '^[AB]='",
    "eval 'echo evaled'", "x='echo via eval'; eval $x", "eval 'a=5'; echo $a", "eval \"echo 'q w'\"", "x=a; eval 'y=$x'; echo $y", ". ./lib.sh; echo $LIBVAR $libfn_result", "read a b < b.txt; echo $a/$b", "read a < a.txt; echo $a; read a < /dev/null; echo $?", "echo 'a  b   c' | { read x y; echo \"[$x][$y]\"; }", "echo 'a b' | { read -r x; echo $x; }", "printf 'a\\\\\\nb\\n' | { read x; echo $x; }", "printf 'a\\\\\\nb\\n' | { read -r x; echo $x; }",
    "exit 3", "exit", "false; exit", "true; exit", "(exit 7); exit", "echo a; exit 2; echo b", "exit 256", "exit 1 2>/dev/null; echo no",
    # running commands
    "nosuchcommand; echo $?", "/nonexistent/prog; echo $?", "./a.txt; echo $?", "sh -c 'exit 9'; echo $?", "sh -c 'kill -9 $$'; echo $?", "sh -c 'kill -15 $$'; echo $?", "./run.sh p q; echo $?", "env FOO=1 sh -c 'echo $FOO'", "command -v echo >/dev/null; echo $?", "true; PATH=/nonexistent; ls; echo $?", "PATH=/usr/bin ls a.txt", "PATH=/usr/bin:/bin; ls a.txt",
    "exec echo replaced; echo not reached", "echo before; exec true; echo not reached",
    # background and wait
    "sleep 0 & wait; echo done", "echo bg & wait; echo fg", "false & wait $!; echo $?", "(sleep 0; exit 3) & wait $!; echo $?", "echo a & wait; echo b & wait; echo c", "sleep 0 & echo $! | grep -c '^[0-9]*$'",
    "echo x | cat & wait", "{ echo a; echo b; } & wait", "wait; echo $?", "wait 99999 2>/dev/null; echo $?",
    # syntax errors (status only)
    "echo a; ; echo b", "if true; then", "echo 'unterminated", "echo a |", "fi", "do", "echo ) x", "(echo a", "{ echo a", "echo a &&", "for i in 1 2; do echo $i", "while true; do", "echo > ", "| cat",
]


def run(shell, script, d, stdin=False):
    env = {"LC_ALL": "C", "PATH": os.environ["PATH"], "HOME": d}
    if stdin:
        p = subprocess.run(shell, input=script.encode(), capture_output=True, cwd=d, env=env, timeout=60)
    else:
        p = subprocess.run(shell + ["-c", script], capture_output=True, cwd=d, env=env, timeout=60, stdin=subprocess.DEVNULL)
    return p.stdout, p.returncode, p.stderr


def random_cases(r, n):
    words = ["a", "b c", "x*", "$v", "${v:-d}", "'q w'", '"e  f"', "*.txt", "[ab].txt", "$((1+2))", "$(echo z)", "a\\ b", "~"]
    cmds = ["echo {w} {w}", "printf '%s\\n' {w} {w}", "cat a.txt", "ls *.txt", "true", "false", "echo {w}", "test -f a.txt", "wc -l < b.txt", "sort -r list.txt"]
    out = []
    for _ in range(n):
        # Pipeline stages run concurrently, so a stage that writes a file while another globs, or a stage that is killed by
        # SIGPIPE before it gets to write, makes the result timing-dependent in every shell. The generator therefore puts
        # output redirections only on the LAST stage and writes to o.out (which no *.txt glob matches).
        def cmd(last=False, redir=True):
            c = r.choice(cmds).format(w=r.choice(words))
            if r.random() < .2: c += r.choice([" 2>&1", " 2>/dev/null", " < a.txt"])
            if last and redir and r.random() < .2: c += r.choice([" > o.out", " >> o.out"])
            return c
        def pipe(redir=True):
            k = r.randint(1, 3)
            return " | ".join(cmd(i == k - 1, redir) for i in range(k))
        def andor(redir=True):
            s = pipe(redir)
            for _ in range(r.randint(0, 2)): s += r.choice([" && ", " || "]) + pipe(redir)
            return s
        def stmt():
            k = r.random()
            if k < .6: return andor()
            if k < .7: return "v=" + r.choice(["1", "'a b'", "''", "x*"])
            if k < .8: return "if " + andor() + "; then " + andor() + "; else " + andor() + "; fi"
            if k < .9: return "for i in " + " ".join(r.choice(words) for _ in range(r.randint(0, 3))) + "; do " + andor() + "; done"
            return "{ " + andor(False) + "; } | " + pipe()
        out.append("; ".join(stmt() for _ in range(r.randint(1, 4))) + "; echo st=$?; cat o.out 2>/dev/null")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--zish", default=ZISH)
    ap.add_argument("--random", type=int, default=0)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--expect-fail", action="store_true")
    ap.add_argument("-v", action="store_true")
    a = ap.parse_args()
    zish = os.path.abspath(a.zish)
    cases = list(CASES) + random_cases(random.Random(a.seed), a.random)
    pristine = tempfile.mkdtemp(prefix="shfx."); fixtures(pristine)
    d = tempfile.mkdtemp(prefix="shrun.")
    fails = 0
    try:
        for c in cases:
            res = []
            for sh in (["dash"], [zish]):
                shutil.rmtree(d, ignore_errors=True); shutil.copytree(pristine, d)
                res.append(run(sh, c, d))
            g, z = res
            if g[0] != z[0] or g[1] != z[1]:
                fails += 1
                if fails <= 12 or a.v:
                    print(f"DIFF  {c!r}")
                    if g[1] != z[1]: print(f"   status dash={g[1]} zish={z[1]}")
                    if g[0] != z[0]: print(f"   stdout dash={g[0][:160]!r}\n          zish={z[0][:160]!r}")
                    if a.v: print(f"   stderr zish={z[2][:200]!r}")
    finally:
        shutil.rmtree(d, ignore_errors=True); shutil.rmtree(pristine, ignore_errors=True)
    if a.expect_fail:
        print(f"{len(cases)} cases, {fails} differ: " + ("the broken build was caught" if fails else "NOT CAUGHT"))
        return 0 if fails else 1
    print(f"{len(cases)} cases, {fails} differ")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
