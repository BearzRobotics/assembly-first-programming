#!/usr/bin/env python3
"""check_chapter.py - everything Chapter 10 claims that the prose check cannot pin: the recovered model against the real
program on random inputs, the three labs' scripts against the answer key, and the strerror table against curl's own header."""
import os, random, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # python3 -I does not do it
import curlkey

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=300, **kw)


# 1. the recovered model against the real program on 300 random inputs -----------------------------------------------
random.seed(9)
alpha = "abcdefghijklmnopqrstuvwxyzABCXYZ-_0123456789"
mismatch = 0
for _ in range(300):
    lines = []
    for _ in range(random.randint(1, 8)):
        name = "".join(random.choice(alpha) for _ in range(random.randint(1, 22)))
        qty = random.choice(["0", "1", "7", "99", "100", "12", "x", "", "007", "5a", str(random.randint(1, 120))])
        code = random.choice(["ff", "0", "1a2b", "zz", "DEAD", "beef", "00000001", "123456789", "fffffffff"])
        line = " ".join(w for w in (name, qty, code) if w != "")
        if random.random() < 0.2:
            line = "  " + line.replace(" ", "   ")
        lines.append(line)
    data = ("\n".join(lines) + "\n").encode()
    a = subprocess.run(["./out/recfilter"], input=data, capture_output=True)
    b = subprocess.run([sys.executable, "-I", "model_recfilter.py"], input=data, capture_output=True)
    if (a.stdout, a.returncode) != (b.stdout, b.returncode):
        mismatch += 1
check(mismatch == 0, "model_recfilter.py agrees with the real recfilter (output and exit status) on 300 random inputs")
key_out = run(["./out/recfilter_key"], input=open("samples/records.txt").read()).stdout
check(key_out == run(["./out/recfilter"], input=open("samples/records.txt").read()).stdout, "the stripped and the symbol build behave identically")

# 2. the answer-key addresses the text uses ---------------------------------------------------------------------------
syms = {}
for l in run(["nm", "-S", "out/recfilter_key"]).stdout.splitlines():
    p = l.split()
    if len(p) == 4:
        syms[p[3]] = int(p[0], 16)
check(syms.get("main") == 0x4013F7 and syms.get("handle_line") == 0x4012CD and syms.get("copy_name") == 0x40121B
      and syms.get("parse_qty") == 0x401180 and syms.get("parse_code") == 0x4011CE and syms.get("checksum") == 0x40127A,
      "the six function addresses the text uses (main 0x4013f7 ... checksum 0x40127a) are right")

# 3. the watchpoint log ------------------------------------------------------------------------------------------------
out = run([sys.executable, "-I", "watchlog.py", "out/recfilter", "out/recfilter_key", "0x40121b", "samples/records.txt", "4"]).stdout
rows = [l.split() for l in out.splitlines()[1:]]
check([(r[1], r[-1]) for r in rows] == [("write", "copy_name"), ("read", "checksum"), ("read", "libc"), ("read", "libc")],
      "watchlog: the first byte of the name is written by copy_name, read by checksum, then read twice in libc")

# 4. the call trace -----------------------------------------------------------------------------------------------------
out = run([sys.executable, "-I", "calltrace.py", "out/recfilter", "samples/records.txt"]).stdout
check("eax = 0x10bcbb7a" in out and "*rsi = 0xff" in out and "'BOLT'" in out, "calltrace: BOLT, 7, 0xff give the checksum 0x10bcbb7a")

# 5. curl: the URL chain and the request --------------------------------------------------------------------------------
out = run([sys.executable, "-I", "urlflow.py", "url", "file:///tmp/book2-ch9/hello.txt"]).stdout
chain = re.findall(r"^  (\w+)\s+\+0x", out, re.M)
check(chain == ["curl_url_set", "config2setopts", "create_single", "create_transfer", "operate", "main"],
      "urlflow url: curl_url_set <- config2setopts <- create_single <- create_transfer <- operate <- main")
check(all(curlkey.func_at(a)[0] == n for a, n in ((0x553E0, "curl_url_set"), (0xE1C0, "config2setopts"), (0xDDA0, "main"))),
      "the answer key puts curl_url_set at 0x553e0, config2setopts at 0xe1c0 and main at 0xdda0")
out = run([sys.executable, "-I", "urlflow.py", "send"]).stdout
check("88 bytes" in out and "[heap]" in out and "Curl_http" in out and "cf_socket_send" in out,
      "urlflow send: an 88-byte request in [heap], sent from cf_socket_send with Curl_http higher up the chain")

# 6. the strerror table against curl's own sources ----------------------------------------------------------------------
tarball = os.path.join(HERE, "..", "..", "case-study", "src", "curl-8.23.0")
table = {}
for l in run([sys.executable, "-I", "strerror_table.py"]).stdout.splitlines():
    m = re.match(r"\s*(\d+)\s+(.*)$", l)
    table[int(m.group(1))] = m.group(2)
check(len(table) == 102 and table[7] == "Could not connect to server" and table[0] == "No error", "strerror_table: 102 codes, 0 = No error, 7 = Could not connect to server")
src = open(os.path.join(tarball, "lib", "strerror.c"), encoding="utf-8").read()
hdr = open(os.path.join(tarball, "include", "curl", "curl.h"), encoding="utf-8").read()
# curl.h: the CURLcode enum; a name without "= N" is the previous value plus one
block = hdr[hdr.index("CURLE_OK = 0"):]
block = block[:block.index("} CURLcode;")]
block = re.sub(r"/\*.*?\*/", "", block, flags=re.S)
codes, cur = {}, -1
for m in re.finditer(r"\b(CURLE_[A-Z0-9_]+)\b\s*(?:=\s*(\d+))?\s*,", block):
    cur = int(m.group(2)) if m.group(2) else cur + 1
    codes[m.group(1)] = cur
agree = checked = 0
for name, n in codes.items():
    mm = re.search(r"case %s:\s*return\s*((?:\"(?:[^\"\\]|\\.)*\"\s*)+);" % name, src)   # adjacent string literals are one string
    if mm and n in table:
        checked += 1
        agree += table[n] == "".join(re.findall(r"\"((?:[^\"\\]|\\.)*)\"", mm.group(1)))
check(checked > 80 and agree == checked, f"strerror_table: {agree} of {checked} messages equal lib/strerror.c's for the same CURLE_ name and number")
check(codes.get("CURLE_COULDNT_CONNECT") == 7 and len(codes) > 90, f"include/curl/curl.h: {len(codes)} CURLE_ names, CURLE_COULDNT_CONNECT is 7")
r = run([os.path.join(HERE, "..", "..", "case-study", "out", "stripped", "src", "curl"), "-sS", "http://127.0.0.1:18099/"])
check(r.returncode == 7 and "Could not connect to server" in r.stderr, "a closed port: exit status 7 and the message of code 7")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
