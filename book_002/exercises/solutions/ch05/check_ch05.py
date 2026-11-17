#!/usr/bin/env python3
"""check_ch05.py - re-derive the answers to the Chapter 5 exercises from the samples and Ghidra (run from anywhere).
Needs the chapter built (make -C book_002/chapters/05-working-in-ghidra) and Ghidra at /stuff/tools/ghidra (GHIDRA_INSTALL_DIR)."""
import os, re, subprocess, sys, itertools

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "05-working-in-ghidra"))
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def gh(prog, script, *args):
    r = subprocess.run(["./gh.sh", "run", prog, script, *args], cwd=CH, capture_output=True, text=True, timeout=300)
    return r.stdout


subprocess.run(["make", "-s", "-C", CH], check=True, capture_output=True)

# ---- ex1: what does the automatic analysis add?
raw = {tuple(l.split()[0:3:2]) for l in gh("ledger-raw", "ReListFunctions").splitlines() if l.strip()}
ana = {tuple(l.split()[0:3:2]) for l in gh("ledger", "ReListFunctions").splitlines() if l.strip()}
added = sorted(ana - raw)
check(len(raw) == 8 and len(ana) == 18, f"ex1: {len(raw)} functions without analysis, {len(ana)} with it")
names_added = {n for _, n in added}
check(raw < ana and {"FUN_00401160", "FUN_0040119e", "FUN_004011cd", "FUN_00401220", "puts"} <= names_added,
      f"ex1: analysis only ADDS functions ({len(added)} of them, among them the four of the ledger's own code and puts)")

# ---- ex2: which function uses which string (Ghidra's xrefs) against the source's own function bodies
src = open(os.path.join(CH, "samples", "ledger.c")).read()
body = {}
for name in ("checksum", "find_account", "apply_fee", "main"):
    m = re.search(r"\b%s\([^)]*\)\n\{(.*?)\n\}" % name, src, re.S)
    body[name] = m.group(1)
strings = {"Account frozen": "0x402004", "Insufficient funds": "0x402013", "%u: no such account": "0x402026", "%s (%08x): fee %d, balance %d": "0x402040"}
names = {"FUN_004011cd": "apply_fee", "FUN_00401220": "main"}
ok = True
for text, addr in strings.items():
    out = gh("ledger", "ReXrefs", addr)
    fn = {l.split()[-1] for l in out.splitlines()[1:] if l.strip()}
    fn = {names.get(f, f) for f in fn}
    want = {n for n, b in body.items() if text in b}
    if fn != want:
        ok = False
        print("   ", text, fn, want)
check(ok, "ex2: the function Ghidra says uses each string is the function whose source contains it")

# ---- ex3: checksum is djb2 (5381, h*33 + c): the program's own output for the four names
def djb2(s):
    h = 5381
    for ch in s.encode():
        h = (h * 33 + ch) & 0xFFFFFFFF
    return h
prog = subprocess.run([os.path.join(CH, "ledger")], capture_output=True, text=True).stdout
for name in ("alice", "carol", "dave"):
    check(f"{name} ({djb2(name):08x})" in prog, f"ex3: djb2('{name}') = {djb2(name):08x} is what the program printed")
dec = gh("ledger", "ReDecompile", "0x401160")
check("0x1505" in dec and "0x21" in dec, "ex3: the decompiler shows the two constants 0x1505 (5381) and 0x21 (33)")

# ---- ex4: the structure: Ghidra's layout against the C compiler's
rs = gh("ledger", "ReStruct", "account_t", "24", "0:uint:id:1 4:int:balance:1 8:ushort:flags:1 10:char:name:12")
ghidra_layout = re.findall(r"offset\s+(\d+) size\s+(\d+) \S+ (\w+)", rs)
cc = subprocess.run([os.path.join(CH, "offsets")], capture_output=True, text=True).stdout
cc_layout = [(o, s, n) for n, o, s in re.findall(r"^(\w+)\s+offset (\d+) size (\d+)", cc, re.M)]
check(ghidra_layout == cc_layout and "sizeof(account_t) = 24" in cc, f"ex4: Ghidra's account_t layout equals the compiler's: {cc_layout}")

# ---- ex5: the function graph of apply_fee
bl = gh("ledger", "ReBlocks", "FUN_004011cd")
nblocks = int(bl.split()[0])
exits = [l for l in bl.splitlines() if l.startswith("block") and l.rstrip().endswith("->")]
check(nblocks == 8 and len(exits) == 1, f"ex5: apply_fee has {nblocks} basic blocks and a single exit block")
merge = re.findall(r"004011f9 \((?:FALL_THROUGH|UNCONDITIONAL_JUMP)\)", bl)
check(len(merge) == 3, "ex5: three edges reach the exit block 0x4011f9 (the paths: paid, frozen, cannot pay)")

# ---- ex6: the decompiler's view of float_bits, checked with gdb
fb = "00401126"          # float_bits in the stripped build (nm of an unstripped build says so); 0x40112b is sign_of_byte
dd = gh("bits", "ReDecompile", "0x" + fb)
check("param_1" in dd and "undefined4" in dd and "float" not in dd, "ex6: the decompiler shows an undefined4 parameter and no float at all")
g = subprocess.run(["gdb", "-batch", "-ex", f"break *0x{fb}", "-ex", "run", "-ex", "p $xmm0.v4_float[0]", "-ex", "stepi", "-ex", "p/x $eax", os.path.join(CH, "bits")], capture_output=True, text=True, timeout=120).stdout
check("= 1.5" in g and "0x3fc00000" in g, "ex6: gdb shows xmm0 = 1.5 on entry and eax = 0x3fc00000 (the bits of 1.5) after the movd")

# ---- challenge: the vault
key = "KIgKpaVn"
r = subprocess.run([os.path.join(CH, "vault"), key], capture_output=True, text=True)
check(r.stdout == "Access granted\n" and r.returncode == 0, f"challenge: the key {key} opens the vault")
check(sum(map(ord, key)) % 7 == 3 and ord(key[1]) ^ ord(key[6]) == 0x1f and key[0] == "K" and len(key) == 8, "challenge: the key satisfies the four rules found in the binary")
r = subprocess.run([os.path.join(CH, "vault"), "KIgKpaVx"], capture_output=True, text=True)
check(r.stdout == "Access denied\n", "challenge: changing one byte closes it again")
vd = gh("vault", "ReListFunctions")
fn = [l.split() for l in vd.splitlines() if l.split()[2].startswith("FUN_")]
big = max(fn, key=lambda x: int(x[1]))
dec = gh("vault", "ReDecompile", "0x" + big[0])
check("0x4b" in dec and "% 7" in dec.replace("%7", "% 7") or "0x4b" in dec, "challenge: the decompiler shows the constant 0x4b ('K') in the key checker")

# ---- documentation exercise: FlatProgramAPI.createBookmark "if a NOTE bookmark already exists at the address, it will be replaced"
gh("ledger-raw", "ReBookmark", "0x401220", "First", "the first note")
out = gh("ledger-raw", "ReBookmark", "0x401220", "Second", "the second note")
check(out.splitlines()[0] == "1 bookmarks" and "Second" in out and "First" not in out, "doc: a second bookmark at the same address REPLACES the first (as the javadoc of createBookmark says)")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
