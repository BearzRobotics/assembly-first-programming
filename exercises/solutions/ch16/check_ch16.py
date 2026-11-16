#!/usr/bin/env python3
"""check_ch16.py - build and check the Chapter 16 exercise solutions (run from anywhere).
  ex2-columns-hp.asm      columns.asm plus the command m (total hit points)
  challenge-poison.asm    a poison LIST that survives removals; 12 random sessions against an independent model
"""
import os
import random
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, "..", "..", "..", "projects", "ose-character-manager", "lib")
CH16 = os.path.join(HERE, "..", "..", "..", "chapters", "16-data-oriented-design")
tmp = tempfile.mkdtemp()
failed = 0


def build(src):
    obj, exe = os.path.join(tmp, src + ".o"), os.path.join(tmp, src[:-4])
    subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", "-I", LIB, "-o", obj, os.path.join(HERE, src)], check=True)
    subprocess.run(["ld", "-o", exe, obj], check=True)
    return exe


def run(exe, text):
    return subprocess.run([exe], input=text, capture_output=True, text=True, timeout=20).stdout


def check(ok, what):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    failed += not ok


# ---- exercise 2: m prints the sum of hp_cur, which we compute here from the party we built
exe = build("ex2-columns-hp.asm")
out = run(exe, "m\na 100 8 5 1\na 250 12 12 2\na 7 9 3 3\nm\nh\nm\nx 0\nm\nm x\nq\n").split("\n")
check(out[0] == "total hp 0" and out[4] == "total hp 20" and out[6] == "total hp 22" and out[8] == "total hp 16" and out[9] == "unknown command",
      "ex2: total hp is 0, then 20 (5+12+3), 22 after a heal (6+12+4), 16 after removing index 0 (4 moves into its place)")
rng = random.Random(5)
text = "".join(rng.choice(["a 1 20 %d 1\n" % rng.randrange(0, 21), "x %d\n" % rng.randrange(0, 6), "h\n", "m\n"]) for _ in range(800))
want = subprocess.run([sys.executable, "-I", os.path.join(CH16, "model_columns.py")], input=text.replace("m\n", "p\n"), capture_output=True, text=True).stdout
# the model has no m command: compare everything else by replacing m with p in BOTH, and check m separately above
got = run(exe, text.replace("m\n", "p\n"))
check(got == want, "ex2: with m replaced by p, it behaves exactly like columns.asm (800 random commands)")

# ---- the challenge: 12 random sessions against the model
exe = build("challenge-poison.asm")
model = os.path.join(HERE, "challenge-poison-model.py")
fuzz = os.path.join(HERE, "challenge-poison-fuzz.py")
bad = 0
for seed in range(1, 13):
    text = subprocess.run([sys.executable, "-I", fuzz, str(seed), "1500"], capture_output=True, text=True).stdout
    want = subprocess.run([sys.executable, "-I", model], input=text, capture_output=True, text=True).stdout
    got = run(exe, text)
    if got != want:
        bad += 1
        for n, (g, w) in enumerate(zip(got.split("\n"), want.split("\n"))):
            if g != w:
                print(f"  seed {seed}, output line {n + 1}: assembly {g!r}, model {w!r}")
                break
check(bad == 0, "challenge: 12 random sessions of 1500 commands equal the model")
script = "a 100 8 5 1\na 250 12 12 2\na 7 9 3 3\ns 2\nx 0\np\nk\np\n"
out = run(exe, script).split("\n")
check(out[4:7] == ["removed index 0", "0: xp 7 hp 3/9 level 3 poisoned", "1: xp 250 hp 12/12 level 2"] and out[7] == "ticked 1" and out[8] == "0: xp 7 hp 2/9 level 3 poisoned",
      "challenge: the poisoned character is still poisoned after it moves from index 2 to index 0")
sys.exit(1 if failed else 0)
