#!/usr/bin/env python3
"""check_ch01.py - re-derive the answers of Chapter 1's exercises from the two sample binaries (run from anywhere)."""
import os, re, struct, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "01-what-is-reverse-engineering")
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def sh(cmd, **kw):
    p = subprocess.run(cmd, shell=True, cwd=CH, capture_output=True, text=True, timeout=120, **kw)
    return p.returncode, p.stdout + p.stderr


subprocess.run(["make", "-s"], cwd=CH, check=True)

# ex1: file and strings
_, out = sh("file hello-secret")
check("ELF 64-bit LSB executable, x86-64" in out and "dynamically linked" in out and "not stripped" in out, "ex1: file says 64-bit x86-64 ELF, dynamically linked, not stripped")
_, out = sh("strings hello-secret")
check(all(x in out.split("\n") for x in ("usage: hello-secret PASSPHRASE", "open-sesame", "The door opens.", "The door stays shut.", "puts", "strcmp")), "ex1: strings shows the usage line, the passphrase, both messages, puts and strcmp")

# ex2: strcmp signs from ltrace
vals = {}
for g in ("open-sesame", "zzz", "aaa"):
    _, out = sh(f"ltrace -e strcmp ./hello-secret {g} 2>&1")
    m = re.search(r"strcmp\(.*\)\s+= (-?\d+)", out)
    vals[g] = int(m.group(1)) if m else None
check(vals["open-sesame"] == 0 and vals["zzz"] > 0 and vals["aaa"] < 0, f"ex2: strcmp is 0, positive, negative for open-sesame, zzz, aaa (here {vals['open-sesame']}, {vals['zzz']}, {vals['aaa']})")

# ex3: eax at the test instruction (found from the disassembly, not hard-coded)
_, dis = sh("objdump -d -M intel --no-show-raw-insn --disassemble=main hello-secret")
m = re.search(r"([0-9a-f]+):\s+test\s+eax,eax", dis)
test_addr = "0x" + m.group(1)
eax = {}
for g in vals:
    _, out = sh(f"gdb -q -batch -ex 'set debuginfod enabled off' -ex 'break *{test_addr}' -ex 'run {g}' -ex 'p/d $eax' hello-secret 2>&1 | grep '^\\$'")
    eax[g] = int(out.split("=")[1])
check(eax == vals, f"ex3: $eax at the test instruction ({test_addr}) equals strcmp's return value: {eax}")
check(re.search(r"jne\s+[0-9a-f]+ <main\+0x53>", dis) is not None, "ex3: the decision is a jne right after the test")

# ex4: one write to fd 1, no socket/connect
_, tr = sh("strace ./hello-secret guess 2>&1 >/dev/null")
writes = re.findall(r'^write\((\d+), ', tr, re.M)
check(writes == ["1"], "ex4: exactly one write, to file descriptor 1")
check(re.search(r"\b(socket|connect)\(", tr) is None, "ex4: no socket or connect call")

# ex5: file offset vs virtual address
_, out = sh("strings -t x hello-secret | grep open-sesame")
off = int(out.split()[0], 16)
_, dis = sh("objdump -d -M intel --no-show-raw-insn --disassemble=main hello-secret")
addrs = [int(x, 16) for x in re.findall(r"mov\s+esi,(0x[0-9a-f]+)", dis)]
check(addrs == [off + 0x400000], f"ex5: the address loaded into esi ({addrs[0]:#x}) is the file offset ({off:#x}) + 0x400000")
_, lo = sh("readelf -lW hello-secret")
first = re.search(r"LOAD\s+0x0+\s+(0x[0-9a-f]+)", lo)
check(first is not None and int(first.group(1), 16) == 0x400000, "ex5: the first LOAD segment maps file offset 0 at 0x400000")

# ex6: the log has entries with predictions
log = open(os.path.join(HERE, "ex6-log.md")).read()
check(log.count("Prediction:") >= 4 and "Open questions" in log, "ex6: the sample log has at least four entries with predictions and an 'Open questions' section")
for g, want in (("open-sesame", 0), ("guess", 1)):
    check(subprocess.run([os.path.join(CH, "hello-secret"), g], capture_output=True).returncode == want, f"ex6: ./hello-secret {g} exits {want}")

# challenge: derive hello-vault's passphrase from the binary alone
_, out = sh("nm hello-vault")
sym = int(re.search(r"^([0-9a-f]+) r locked$", out, re.M).group(1), 16)
_, dis = sh("objdump -d -M intel --no-show-raw-insn --disassemble=main hello-vault")
key = int(re.search(r"xor\s+eax,(0x[0-9a-f]+)", dis).group(1), 16)
n = int(re.search(r"cmp\s+QWORD PTR \[rbp-0x10\],(0x[0-9a-f]+)", dis).group(1), 16)
data = open(os.path.join(CH, "hello-vault"), "rb").read()
# virtual address -> file offset through the program headers
phoff, phentsize, phnum = struct.unpack_from("<QHH", data, 0x20)[0], *struct.unpack_from("<HH", data, 0x36)
fo = None
for i in range(phnum):
    t, fl, o, va, pa, fsz, msz, al = struct.unpack_from("<IIQQQQQQ", data, phoff + i * phentsize)
    if t == 1 and va <= sym < va + fsz:
        fo = o + (sym - va)
secret = bytes(b ^ key for b in data[fo:fo + n]).decode()
check(secret == "lantern-42", f"challenge: length {n}, XOR key {key:#x}, table at {sym:#x} (file offset {fo:#x}) decode to {secret!r}")
check(subprocess.run([os.path.join(CH, "hello-vault"), secret], capture_output=True).returncode == 0, "challenge: ./hello-vault with that passphrase exits 0")
_, out = sh("ltrace ./hello-vault guess 2>&1")
check("strlen(" in out and "strcmp" not in out, "challenge: ltrace shows strlen and no strcmp")
_, out = sh("strings hello-vault")
check("lantern-42" not in out, "challenge: the passphrase is not visible to strings")
check("log" in open(os.path.join(HERE, "challenge-vault-log.md")).read().lower() and "lantern-42" in open(os.path.join(HERE, "challenge-vault-log.md")).read(), "challenge: the log states the passphrase")

# doc: strings defaults
with tempfile.NamedTemporaryFile(delete=False) as f:
    f.write(b"abc\0abcd\0")
_, a = sh(f"strings {f.name}")
_, b = sh(f"strings -n 3 {f.name}")
check(a.split() == ["abcd"] and b.split() == ["abc", "abcd"], "doc: strings hides the 3-byte string by default and shows it with -n 3")
os.unlink(f.name)
_, man = sh("man strings 2>/dev/null | col -b | tr -s ' \\n' ' '")
check("default minimum length of 4" in man, "doc: the manual says the default minimum length is 4")

sh("make -s clean")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
