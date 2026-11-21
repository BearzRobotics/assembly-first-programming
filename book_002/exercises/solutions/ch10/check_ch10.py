#!/usr/bin/env python3
"""check_ch10.py - rebuild and check every solution of Chapter 10 (run `make` in the chapter first)."""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "10-following-data-through-a-program")
os.chdir(CH)
sys.path.insert(0, CH)
import curlkey
sys.path.insert(0, HERE)
import importlib.util
spec = importlib.util.spec_from_file_location("decode", os.path.join(HERE, "challenge-decode.py"))
decode = importlib.util.module_from_spec(spec)
spec.loader.exec_module(decode)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=300, **kw)


def dis(binary, lo, hi):
    return run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={lo:#x}", f"--stop-address={hi:#x}", binary]).stdout


# ex1: the 128-byte buffer ------------------------------------------------------------------------------------------
main = dis("out/recfilter", 0x4013F7, 0x40143E)
check("mov    esi,0x80" in main and "sub    rsp,0x88" in main and "mov    rbp,rsp" in main and "fgets@plt" in main,
      "ex1: main has sub rsp,0x88, rbp = rsp, and fgets(rbp, 0x80, stdin)")

# ex2: the longest name ---------------------------------------------------------------------------------------------
out = run(["./out/recfilter"], input="abcdefghijklmnopqrstuvwxyzabcd 5 ff\n").stdout
check(out.startswith("OK ABCDEFGHIJKLMNO ") and out.split()[1] == "ABCDEFGHIJKLMNO", "ex2: a 30-character name comes out as 15 upper-case characters")
hl = dis("out/recfilter", 0x4012CD, 0x401400)
check("mov    edx,0x10" in hl, "ex2: handle_line passes 0x10 as copy_name's third argument")
cn = dis("out/recfilter", 0x40121B, 0x401272)
check("lea    r10d,[rdx-0x1]" in cn, "ex2: copy_name bounds the loop at n - 1")

# ex3: the first byte of the line -----------------------------------------------------------------------------------
out = run([sys.executable, "-I", "watchlog.py", "out/recfilter", "out/recfilter_key", "0x4012cd", "samples/records.txt", "5"]).stdout
rows = [l.split() for l in out.splitlines()[1:]]
check([(r[1], r[-1]) for r in rows] == [("read", "handle_line"), ("read", "handle_line"), ("read", "copy_name"), ("write", "libc"), ("read", "handle_line")],
      "ex3: line[0] is read twice by handle_line, read by copy_name, overwritten by the next fgets (libc), read again")

# ex4: from the output back to the input -----------------------------------------------------------------------------
name = b"SPROCKET-WITH-A"
h = 7
for c in name:
    h = (h * 31 + c) & 0xFFFFFFFF
qty = (10 - 1) // 3
code = (0x83EE705B - (((h ^ qty) * 33) & 0xFFFFFFFF)) & 0xFFFFFFFF
check(qty == 3 and code == 0xBEEF, f"ex4: qty = {qty}, code = {code:#x}")
check(run([sys.executable, "-I", "model_recfilter.py"], input="sprocket-with-a 3 beef\n").stdout.strip() == "OK SPROCKET-WITH-A 10 83ee705b",
      "ex4: the model prints OK SPROCKET-WITH-A 10 83ee705b for sprocket-with-a 3 beef")

# ex5: a longer chain --------------------------------------------------------------------------------------------------
a = run([sys.executable, "-I", "urlflow.py", "url", "file:///tmp/book2-ch9/hello.txt"]).stdout
b = run([sys.executable, "-I", "urlflow.py", "url", "http://127.0.0.1:18097/hello.txt"]).stdout
fa = re.findall(r"^  (\w+)\s+\+0x\w+\s+\(function starts at (0x[0-9a-f]+), (\d+) bytes", a, re.M)
fb = re.findall(r"^  (\w+)\s+\+0x\w+\s+\(function starts at (0x[0-9a-f]+), (\d+) bytes", b, re.M)
check(fa == fb and max(fa, key=lambda t: int(t[2]))[:1] == ("config2setopts",) and max(int(t[2]) for t in fa) == 11346,
      "ex5: the http:// chain equals the file:// chain; the largest function is config2setopts (11346 bytes)")

# ex6: a header on the wire -----------------------------------------------------------------------------------------------
a = run([sys.executable, "-I", "urlflow.py", "send"]).stdout
b = run([sys.executable, "-I", "urlflow.py", "send", "-H", "X-Lab: 1"]).stdout
la = int(re.search(r"asked to send (\d+) bytes", a).group(1))
lb = int(re.search(r"asked to send (\d+) bytes", b).group(1))
check((la, lb) == (88, 98) and lb - la == len("X-Lab: 1") + 2 and 'Accept: */*\\r\\nX-Lab: 1\\r\\n\\r\\n' in b, "ex6: 88 -> 98 bytes, the header after Accept")

# challenge ----------------------------------------------------------------------------------------------------------------
cipher = open("samples/cipher.hex").read().strip()
plain = decode.decode(cipher)
check(plain == "the key is under the third stone", f"challenge: the secret is {plain!r}")
enc = run(["./out/mystery_pipe"], input=plain + "\n").stdout.strip()
check(enc == cipher, "challenge: the real (stripped) program encodes the answer to samples/cipher.hex")
table = bytes.fromhex(run(["objdump", "-s", "-j", ".rodata", "out/mystery_pipe"]).stdout.split("402010 ")[1][:19].replace(" ", ""))
check(table == bytes([0x5A, 0x11, 0xC3, 0x7E, 0x08, 0xF2, 0x39, 0xA4]), "challenge: the eight table bytes at 0x402010 are the ones in challenge-decode.py")

# doc: the fifth watchpoint -------------------------------------------------------------------------------------------------
out = run(["gdb", "-batch", "-x", os.path.join(HERE, "doc-watchpoints.gdb"), "out/recfilter"])
msg = out.stdout + out.stderr
check("Could not insert hardware watchpoint 6." in msg and "too many hardware breakpoints/watchpoints" in msg,
      "doc: the fifth access watchpoint (number 6) cannot be inserted")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
