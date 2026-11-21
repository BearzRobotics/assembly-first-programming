#!/usr/bin/env python3
"""check_ch18.py: re-derives the answers of the Chapter 18 exercises from the samples. Needs the chapter built (make in chapters/18-managed-and-vm-programs)."""
import os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "18-managed-and-vm-programs")
fails = 0


def sh(cmd, cwd=CH, inp=None):
    p = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, timeout=300, input=inp)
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


for args, want in [("5 -7 20", "39 small"), ("150", "150 medium"), ("600 450", "1000 large"), ("-300", "600 large")]:
    check("ex1: Tally " + args, sh("java -cp out Tally " + args), want)
check("ex1: Ghidra's decompilation of weight", sh("../../tools/ghidra.sh out/Tally.class decompile weight_int_int | grep -E 'param1 (<|=)'").replace("\n", "|").replace("|    ", "|"),
      "if (param1 < 0) {|param1 = param1 * -2;")
check("ex2: the header", sh("python3 pycdump.py out/ledger.pyc | head -2"), "magic  2b0e0d0a (this interpreter here)\nflags  1 (hash of the source, not checked)")
check("ex2: LIMIT", sh("python3 pycdump.py out/ledger.pyc --consts | head -1 | grep -c ' 500,'"), "1")
check("ex2: 800 bob", sh("python3 out/ledger.pyc", inp="ann 100\nbob 700\n"), "800 bob")
check("ex2: the limit is exclusive", sh("python3 out/ledger.pyc", inp="ann 500\n"), "500 -")
check("ex3: gcd", sh("node run_wasm.js out/calc.wasm gcd 48 18"), "6")
check("ex3: steps", sh("node run_wasm.js out/calc.wasm steps 6 | tr '\\n' ' '"), "import report(6) import report(3) import report(10) import report(5) import report(16) import report(8) import report(4) import report(2) 8")
check("ex3: calls in a fresh instance", sh("node run_wasm.js out/calc.wasm calls"), "0")
check("ex3: the data segment", sh("wasm-objdump -s out/calc.wasm | grep 'calc v1' | wc -l"), "1")
check("ex4: jit tiers", sh("./jit.sh"), "default:             tiers [3 4 ]\n-Xint (no JIT):      tiers []\nstop at level 1:     tiers [1 ]")
check("ex4: same output in every mode", sh("java -Xint -cp out Hot") + " " + sh("java -cp out Hot"), "294343786 294343786")
check("challenge: Vault", sh("java -cp out Vault falcon"), "open")
check("challenge: Vault, a wrong code", sh("java -cp out Vault falcom"), "closed")
check("challenge: the gate codes", sh("python3 " + os.path.join(HERE, "solve_gate.py")), "nnpplc nnppls")
check("challenge: gate", sh("python3 out/gate.pyc nnpplc; python3 out/gate.pyc nnppls; python3 out/gate.pyc nnpplx"), "granted\ngranted\ndenied")
code = sh("python3 " + os.path.join(HERE, "solve_lock.py"))
check("challenge: the lock code", code, "1702809823")
check("challenge: lock", sh("node run_wasm.js out/lock.wasm check %s; node run_wasm.js out/lock.wasm check 1" % code).replace("\n", " "), "1 0")
check("doc: Tally header", sh("python3 classdump.py out/Tally.class | head -1"), "magic cafebabe   version 69.0   constant pool: 75 entries")
check("doc: weight bytes", sh("python3 classdump.py out/Tally.class --code weight"), "1a 9c 00 0a 05 1a 74 68 a7 00 04 1a ac")
check("doc: javap agrees (ireturn at 12)", sh("javap -c -p -cp out Tally | grep -c '12: ireturn'"), "1")
check("doc: magic number of this Python", sh("python3 -c 'import importlib.util as u; print(u.MAGIC_NUMBER.hex())'"), "2b0e0d0a")
check("javap and classdump agree on the constant pool", sh("javap -v -p -cp out Tally | grep -c '^ *#[0-9]* = '"), "75")
for name, words in [("ex1-answer.md", ["39 small", "1000 large"]), ("ex2-answer.md", ["800 bob", "500 -"]), ("ex3-answer.md", ["6, 3, 10, 5, 16, 8, 4, 2"]),
                    ("ex4-answer.md", ["294343786"]), ("challenge-findings.md", ["falcon", "nnpplc", "1702809823"]), ("doc-answers.md", ["0xac", "69"])]:
    for w in words:
        if w not in md(name):
            fails += 1
            print("FAIL ", name, "does not mention", w)
print("pass" if not fails else "FAIL: %d" % fails)
sys.exit(1 if fails else 0)
