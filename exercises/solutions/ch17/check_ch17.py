#!/usr/bin/env python3
"""check_ch17.py - build and check the Chapter 17 exercise solutions (run from anywhere).

  ex1-answer.md             the by-hand hash, recomputed here and checked against `words`
  ex2-half-load/ (+ ex2-answer.md)  hash_functions.inc with a growth limit of one half: 4096 slots for 1500 keys instead of 2048
  ex3-words-probes.asm      g WORD also prints the slots read
  ex4-answer.md             churn at heavier loads: the numbers are recomputed from the model and from the programs
  ex5-words-nocase.asm      case-insensitive words
  ex6-words-ordered.asm     o WORD: order-preserving delete + hmap_shift
  challenge-dedupe.asm      print each distinct line once (random inputs against Python's own set)
  doc-answers.md            the claims that can be checked are checked
"""
import os
import random
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
LIB = os.path.join(ROOT, "projects", "ose-character-manager", "lib")
CH17 = os.path.join(ROOT, "chapters", "17-hash-tables")
sys.path.insert(0, CH17)
import model_words as mw          # noqa: E402
import check_hash as ch           # noqa: E402

tmp = tempfile.mkdtemp()
failed = 0


def build(src, name=None, incs=(), defsyms=()):
    name = name or os.path.basename(src)[:-4]
    obj, exe = os.path.join(tmp, name + ".o"), os.path.join(tmp, name)
    cmd = ["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g"]
    for i in list(incs) + [LIB]:
        cmd += ["-I", i]
    for d in defsyms:
        cmd += ["--defsym", d]
    subprocess.run(cmd + ["-o", obj, src], check=True)
    subprocess.run(["ld", "-o", exe, obj], check=True)
    return exe


def run(exe, text=""):
    return subprocess.run([exe], input=text.encode("latin-1"), capture_output=True, timeout=60).stdout.decode("latin-1")


def check(ok, what, extra=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        print(extra)
        failed += 1


words = build(os.path.join(CH17, "words.asm"))

# ---- exercise 1
M = 0xFFFFFFFF
x = 0x811C9DC5 ^ 0x61
steps = ((x << 24) & M, (x * 0x193) & M, ((x << 24) + x * 0x193) & M)
text = open(os.path.join(HERE, "ex1-answer.md")).read()
out = run(words, "p a 1\nt\n")
check(steps == (0xA4000000, 0x400C292C, 0xE40C292C) and all(f"0x{v:08x}" in text for v in steps)
      and "slot 12: hash e40c292c row 0 a" in out and mw.fnv1a(b"a") == 0xE40C292C,
      "ex1: FNV-1a of 'a' is 0xe40c292c by the steps in the answer, and `words` puts it in slot 12 of 16")

# ---- exercise 2
exe = build(os.path.join(CH17, "hashquality.asm"), "q_full", defsyms=["HASH=0", "N=1500"])
exe2 = build(os.path.join(CH17, "hashquality.asm"), "q_half", incs=[os.path.join(HERE, "ex2-half-load")], defsyms=["HASH=0", "N=1500"])
a, b = run(exe), run(exe2)
check("1500 keys in 2048 slots (load 73%)" in a and "1500 keys in 4096 slots (load 36%)" in b
      and "average displacement: 1.13" in a and "average displacement: 0.19" in b,
      "ex2: with a limit of one half, 1500 keys get 4096 slots (average displacement 0.19) instead of 2048 (1.13)")

# ---- exercise 3: the model counts the slots read
exe = build(os.path.join(HERE, "ex3-words-probes.asm"))
rng = random.Random(3)
pool = ["w%d" % i for i in range(40)]
lines = ["p %s %d" % (rng.choice(pool), i) for i in range(30)] + ["g %s" % rng.choice(pool) for _ in range(60)]
text = "\n".join(lines) + "\n"
# the model: the same Index, with every get also reporting how many slots hmap_find read
keys, vals, idx = [], [], mw.Index()
want = []
for ln in lines:
    cmd, w = ln.split()[0], ln.split()[1].encode()
    h = mw.fnv1a(w)
    if cmd == "p":
        n = int(ln.split()[2])
        row = idx.find(h, lambda r, w=w: keys[r] == w)
        if row >= 0:
            want.append(f"put {w.decode()} = {n} (was {vals[row]})")
            vals[row] = n
        else:
            keys.append(w); vals.append(n); idx.insert(h, len(keys) - 1)
            want.append(f"put {w.decode()} = {n} (new)")
    else:
        slots_read = 0
        mask = len(idx.slots) - 1 if idx.slots else 0
        row = -1
        if idx.slots:
            i = h & mask
            while True:
                slots_read += 1
                s = idx.slots[i]
                if s is None:
                    break
                if s[0] == h and keys[s[1]] == w:
                    row = s[1]
                    break
                i = (i + 1) & mask
        want.append(f"{w.decode()} = {vals[row]} (slots read: {slots_read})" if row >= 0 else f"{w.decode()}: missing")
got = run(exe, text).split("\n")[:-1]
check(got == want, "ex3: `g` prints the number of slots read, equal to the model's count (90 commands)")

# ---- exercise 4
parts = []
for live in (640, 768):
    for mode in (0, 1):
        exe = build(os.path.join(CH17, "churn.asm"), f"churn_{mode}_{live}", defsyms=[f"MODE={mode}", f"LIVE={live}"])
        parts.append(run(exe) == ch.churn(mode, live))
answers = open(os.path.join(HERE, "ex4-answer.md")).read()
check(all(parts) and "| 640 (62%) | tombstones | 4.01 | 43 | 118 |" in answers and "| 768 (75%) | tombstones | 5.61 | 84 | 20000 |" in answers,
      "ex4: churn at 640 and 768 live keys equals the model, and the table in the answer holds those numbers")

# ---- exercise 5: case-insensitive words, with a model that folds
exe = build(os.path.join(HERE, "ex5-words-nocase.asm"))
out = run(exe, "p Apple 1\ng aPPLE\np APPLE 2\ng apple\nk\nd aPpLe\nn\ng Apple\n")
check(out.split("\n") == ["put Apple = 1 (new)", "aPPLE = 1", "put APPLE = 2 (was 1)", "apple = 2", "keys: Apple", "deleted aPpLe (2)",
                          "0 words, 16 slots", "Apple: missing", ""],
      "ex5: Apple, aPPLE, and APPLE are one key; the first spelling stays in the column")
rng = random.Random(5)
pool = ["Alder", "alder", "ALDER", "Briar", "bRIAR", "Cedar", "cedar", "Elm", "elm", "e[m", "E{M"]
lines = []
for _ in range(2500):
    r = rng.random()
    w = rng.choice(pool)
    lines.append(f"p {w} {rng.randint(0, 99)}" if r < 0.5 else (f"g {w}" if r < 0.8 else f"d {w}"))
text = "\n".join(lines) + "\n"
fold = lambda s: s.encode().translate(bytes(range(65)) + bytes(range(97, 123)) + bytes(range(91, 256)))   # A-Z to a-z only
keys, vals, want = [], [], []
for ln in lines:
    c, w, *rest = ln.split()
    f = fold(w)
    row = next((i for i, k in enumerate(keys) if fold(k) == f), -1)
    if c == "p":
        n = int(rest[0])
        if row >= 0:
            want.append(f"put {w} = {n} (was {vals[row]})"); vals[row] = n
        else:
            keys.append(w); vals.append(n); want.append(f"put {w} = {n} (new)")
    elif c == "g":
        want.append(f"{w} = {vals[row]}" if row >= 0 else f"{w}: missing")
    else:
        if row < 0:
            want.append(f"{w}: missing")
        else:
            want.append(f"deleted {w} ({vals[row]})")
            keys[row], vals[row] = keys[-1], vals[-1]
            keys.pop(); vals.pop()
check(run(exe, text).split("\n")[:-1] == want, "ex5: 2500 random commands, including 'e[m' and 'E{M' (which must NOT fold together), equal a folding model")

# ---- exercise 6: o WORD keeps the order
exe = build(os.path.join(HERE, "ex6-words-ordered.asm"))
rng = random.Random(6)
pool = ["w%d" % i for i in range(30)]
lines = []
for _ in range(3000):
    r = rng.random()
    w = rng.choice(pool)
    lines.append(f"p {w} {rng.randint(0, 99)}" if r < 0.45 else (f"g {w}" if r < 0.6 else (f"o {w}" if r < 0.8 else (f"d {w}" if r < 0.9 else rng.choice(["k", "n"])))))
text = "\n".join(lines) + "\n"
keys, vals, want = [], [], []
for ln in lines:
    parts_ = ln.split()
    c = parts_[0]
    if c in "kn":
        want.append(("keys:" + "".join(" " + k for k in keys)) if keys and c == "k" else ("keys: (none)" if c == "k" else f"{len(keys)} words, {{SLOTS}} slots"))
        continue
    w = parts_[1]
    row = keys.index(w) if w in keys else -1
    if c == "p":
        n = int(parts_[2])
        if row >= 0:
            want.append(f"put {w} = {n} (was {vals[row]})"); vals[row] = n
        else:
            keys.append(w); vals.append(n); want.append(f"put {w} = {n} (new)")
    elif c == "g":
        want.append(f"{w} = {vals[row]}" if row >= 0 else f"{w}: missing")
    elif row < 0:
        want.append(f"{w}: missing")
    elif c == "d":
        want.append(f"deleted {w} ({vals[row]})")
        keys[row], vals[row] = keys[-1], vals[-1]
        keys.pop(); vals.pop()
    else:
        want.append(f"removed {w} ({vals[row]})")
        del keys[row]; del vals[row]
got = run(exe, text).split("\n")[:-1]
# the slot count printed by `n` depends on the history; compare everything else exactly, and `n` by its first part
ok = len(got) == len(want) and all(g == w or (w.endswith("{SLOTS} slots") and re.fullmatch(re.escape(w.split("{")[0]) + r"\d+ slots", g)) for g, w in zip(got, want))
check(ok, "ex6: 3000 random commands, with the order-preserving o and the swap-remove d mixed, equal the model (row order, values, and found/missing)")
# and the index must still be consistent: every key found after the churn
final = run(exe, text + "".join(f"g {k}\n" for k in keys)).split("\n")[len(want):-1]
check(final == [f"{k} = {v}" for k, v in zip(keys, vals)], "ex6: after the churn every remaining key is still found at the right value (the index was shifted correctly)")

# ---- the challenge
exe = build(os.path.join(HERE, "challenge-dedupe.asm"))
check(run(exe, "b\na\nb\n\nc\na\n\nlast").split("\n") == ["b", "a", "", "c", "last", "-- 8 lines, 5 distinct", ""],
      "challenge: distinct lines once each, the empty line included, the last line without a newline counted")
bad = 0
for seed in range(12):
    rng = random.Random(seed)
    vocab = ["".join(rng.choice("abcxyz ") for _ in range(rng.randint(0, 12))) for _ in range(rng.choice([5, 60, 800]))] + ["q" * 100, "q" * 100 + "tail"]
    ls = [rng.choice(vocab) for _ in range(rng.choice([1, 50, 3000]))]
    data = "\n".join(ls) + ("\n" if rng.random() < 0.7 else "")
    seen, outl = set(), []
    n = 0
    for l in (data.split("\n")[:-1] if data.endswith("\n") else data.split("\n")):
        n += 1
        l = l[:100]
        if l not in seen:
            seen.add(l)
            outl.append(l)
    want = "".join(l + "\n" for l in outl) + f"-- {n} lines, {len(outl)} distinct\n"
    if run(exe, data) != want:
        bad += 1
check(bad == 0, "challenge: 12 random inputs (up to 3000 lines, up to 800 distinct, lines of 100+ bytes) equal Python's set")

# ---- the documentation exercise
flags = os.path.join(tmp, "flags.asm")
open(flags, "w").write(""".intel_syntax noprefix
.globl _start
.text
_start:
    mov   eax, 0x811c9da4
    imul  eax, eax, 0x01000193
    mov   ebx, eax
    setc  cl
    seto  dl
    movzx ecx, cl
    movzx edx, dl
    lea   edi, [rcx + rdx*2]        # exit status: CF + 2 * OF
    mov   eax, 60
    syscall
""")
exe = build(flags, "flags")
status = subprocess.run([exe]).returncode
check(status == 3, "doc 2: imul eax, eax, 0x01000193 on 0x811c9da4 sets CF and OF (the product does not fit): exit status 3")
doc = open(os.path.join(HERE, "doc-answers.md")).read()
man = subprocess.run("man 3 hsearch | col -b", shell=True, capture_output=True, text=True).stdout
check("Individual hash table entries can be added, but not deleted" in man and "cannot be changed later" in man and "Individual hash table entries" in doc,
      "doc 1: man 3 hsearch says entries can be added but not deleted and the size cannot be changed (quoted in the answer)")

print("FAIL" if failed else "pass  all Chapter 17 solutions check out")
sys.exit(1 if failed else 0)
