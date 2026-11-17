#!/usr/bin/env python3
"""check_ch11.py - run the Chapter 11 exercise solutions and check every claim in them against the samples (run after `make` in
chapters/11-reconstructing-data-structures, or let this script build what it needs)."""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "11-reconstructing-data-structures"))
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def sh(cmd, cwd=CH):
    return subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, timeout=300)


def dis(binary, a, b):
    return sh(f"./show.sh {binary} {a} {b}").stdout


def gdb(binary, *cmds):
    ex = " ".join(f"-ex '{c}'" for c in cmds)
    return sh(f'gdb -batch -iex "set debuginfod enabled off" {ex} {binary} 2>&1').stdout


def key(binary, typ):
    """field name -> (offset, size) from ptype /o"""
    out = gdb(binary, f"ptype /o {typ}")
    fields = {}
    for m in re.finditer(r"/\*\s+(\d+)(?::\s*\d+)?\s+\|\s+(\d+) \*/\s+[\w\s\*]+?(\w+)(?:\[\d+\])?;", out):
        fields[m.group(3)] = (int(m.group(1)), int(m.group(2)))
    return fields, out


r = sh("make -s out/lab out/lab-sym out/animals out/animals-sym out/inventory out/inventory-sym out/padding out/padding-sym out/curl-stripped out/curl-sym")
check(r.returncode == 0, "the samples build" + ("" if r.returncode == 0 else ": " + r.stderr[-300:]))

# ---- ex1: the fields nobody reads
item, _ = key("out/lab-sym", "struct item")
main = dis("out/lab", "0x40144b", "0x4014aa")
base = 0xe0
stores = {int(m.group(2), 16) - base: (m.group(1), int(m.group(3), 16))
          for m in re.finditer(r"mov\s+(DWORD|BYTE|WORD|QWORD) PTR \[rsp\+(0x[0-9a-f]+)\],(0x[0-9a-f]+)", main)}
check(stores.get(0) == ("DWORD", 1) and stores.get(4) == ("BYTE", 7) and stores.get(6) == ("WORD", 3) and stores.get(8) == ("QWORD", 0x746c6f62),
      "ex1: main stores id=1 (dword@0), kind=7 (byte@4), qty=3 (word@6), 'bolt' (qword@8) into record 0")
check(bytes.fromhex("746c6f62")[::-1] == b"bolt", "ex1: 0x746c6f62 is 'bolt' in little-endian")
check((item["id"][0], item["kind"][0], item["qty"][0], item["name"][0], item["price"][0]) == (0, 4, 6, 8, 24),
      "ex1: the answer key agrees: id 0, kind 4, qty 6, name 8, price 24")

# ---- ex2: array of records vs columns
a = dis("out/lab", "0x401180", "0x4011c9")
b = dis("out/lab", "0x4011c9", "0x401209")
check("add    rax,0x20" in a and "shl    rsi,0x5" in a and "WORD PTR [rax+0x6]" in a and "QWORD PTR [rax+0x18]" in a,
      "ex2: the record loop steps by 0x20 (end = base + n<<5) and reads +6 (word) and +0x18 (qword)")
check("WORD PTR [rsi+rax*2]" in b and "QWORD PTR [rdi+rax*8]" in b and "add    rax,0x1" in b,
      "ex2: the column loop indexes with scale 2 (words) and scale 8 (qwords)")
check(1_000_000 * 32 == 32_000_000 and 1_000_000 * (2 + 8) == 10_000_000 and 32 / 10 == 3.2, "ex2: 32 MB against 10 MB, 3.2 times")
out = sh("out/lab").stdout
check("total_value   1.85" in out and "total_columns 1.85" in out, "ex2: both versions print 1.85")

# ---- ex3: curl_slist_free_all
nm = sh("nm -S out/curl-sym").stdout
check(re.search(r"^00000000000*4b9d0 0*51 [tT] curl_slist_free_all$", nm, re.M) is not None, "ex3: the symbol build puts curl_slist_free_all at 0x4b9d0, 0x51 bytes")
f = dis("out/curl-stripped", "0x4b9d0", "0x4ba21")
check("QWORD PTR [rbx+0x8]" in f and "QWORD PTR [rbp+0x0]" in f and f.count("call   QWORD PTR [r12]") == 2 and "jne    4b9f0" in f,
      "ex3: the loop reads next at +8 before the node is freed, frees data (+0) then the node, until next is null")

# ---- ex4: tags
s = dis("out/lab", "0x4013ec", "0x40144b")
tags = sorted(int(x, 16) for x in re.findall(r"cmp\s+eax,(0x[0-9a-f]+)", s))
check(tags == [1, 2, 3], "ex4: the tag (a dword at +0) is compared with 1, 2 and 3")
check(all(x in s for x in ("[rdi+0x8]", "[rdi+0x10]", "[rdi+0xc]", "[rdi+0x14]")), "ex4: the arms read +8, +0xc, +0x10 and +0x14")
v = gdb("out/lab", "x/gf 0x4020a8", "x/gf 0x4020b0")
m1 = re.search(r"0x4020a8[^:]*:\s+(\S+)", v)
m2 = re.search(r"0x4020b0[^:]*:\s+(\S+)", v)
check(m1 and m2 and float(m1.group(1)) == -1.0 and abs(float(m2.group(1)) - 3.14159) < 1e-9, "ex4: the fall-through value is -1.0 (0x4020a8) and the circle constant is 3.14159 (0x4020b0)")
shp, _ = key("out/lab-sym", "struct shape")
check(shp["tag"] == (0, 4) and shp["r"][0] == 8 and shp["w"][0] == 8 and shp["h"][0] == 16 and shp["x0"][0] == 8 and shp["y1"][0] == 20,
      "ex4: the answer key agrees with the offsets the arms read")

# ---- ex5: the vtables
words = {}
for name, addr in (("Bird", 0x402020), ("Dog", 0x402050)):
    o = gdb("out/animals", f"x/6a {addr:#x}")
    words[name] = [int(w, 16) for w in re.findall(r"0x[0-9a-f]+", o) if not w.startswith(f"{addr:#x}")][:6] if False else None
    ws = []
    for line in o.strip().split("\n"):
        ws += [int(w, 16) for w in line.split("\t")[1:] if w.startswith("0x")]
    words[name] = ws
syms = {}
for line in sh("nm -C out/animals-sym").stdout.split("\n"):
    m = re.match(r"([0-9a-f]+) \w (.*)", line)
    if m:
        syms.setdefault(int(m.group(1), 16), m.group(2))
check([hex(w) for w in words["Bird"]] == ["0x0", "0x4020b0", "0x4014ee", "0x401516", "0x4014ce", "0x4014de"], "ex5: Bird's six vtable words")
check([hex(w) for w in words["Dog"]] == ["0x0", "0x4020d0", "0x401542", "0x40156a", "0x401482", "0x401442"], "ex5: Dog's six vtable words")
check(syms[words["Bird"][5]] == "Bird::legs() const" and syms[words["Dog"][5]] == "Animal::legs() const" and syms[words["Dog"][4]] == "Dog::name() const"
      and syms[words["Bird"][4]] == "Bird::name() const", "ex5: Bird overrides legs(); Dog's legs slot is Animal::legs (inherited); both override name()")

# ---- ex6: padding
p = sh("out/padding").stdout
want = {"a": ([0, 8, 16, 20], 24), "b": ([0, 8, 12, 13], 16), "c": ([0, 2, 4, 8, 16], 24)}
for t, (offs, size) in want.items():
    got = [int(x) for x in re.findall(rf"^  {t}\s+offsetof \w+\s+=\s+(\d+)", p, re.M)]
    sz = int(re.search(rf"^  {t}\s+sizeof = (\d+)", p, re.M).group(1))
    gk, _ = key("out/padding-sym", f"struct {t}")
    check(got == offs and sz == size and sorted(o for o, _ in gk.values()) == sorted(offs), f"ex6: struct {t}: offsets {offs}, size {size} (program and ptype /o agree)")

# ---- challenge: inventory
sm, _ = key("out/inventory-sym", "struct sample")
ck, _ = key("out/inventory-sym", "struct chunk")
cm, cmout = key("out/inventory-sym", "struct cmd")
check((sm["t"][0], sm["v"][0], sm["ok"][0]) == (0, 8, 14) and "total size (bytes):   16" in _ if False else (sm["t"][0], sm["v"][0], sm["ok"][0]) == (0, 8, 14),
      "challenge: struct sample: t@0, v@8, ok@14")
check("total size (bytes):   16" in gdb("out/inventory-sym", "ptype /o struct sample"), "challenge: sizeof(struct sample) is 16")
check((ck["next"][0], ck["used"][0], ck["data"][0]) == (0, 8, 12) and "total size (bytes):   40" in gdb("out/inventory-sym", "ptype /o struct chunk"),
      "challenge: struct chunk: next@0, used@8, data@12, 40 bytes")
check(cm["op"][0] == 0 and cm["addr"][0] == 4 and cm["len"][0] == 8 and cm["val"][0] == 8 and cm["ms"][0] == 4 and "total size (bytes):   12" in cmout,
      "challenge: struct cmd: op@0, the union at +4 (addr@4, len@8 / val@8 / ms@4), 12 bytes")
ss = dis("out/inventory", "0x401150", "0x4011a0")
cc = dis("out/inventory", "0x4011a0", "0x40122b")
cd = dis("out/inventory", "0x40122b", "0x40125a")
check("add    rdi,0x10" in ss or "add    rax,0x10" in ss or "shl" in ss, "challenge: sample_sum steps by 16 bytes")
check(all(x in ss for x in ("WORD PTR [rdi+0x8]", "WORD PTR [rdi+0xa]", "WORD PTR [rdi+0xc]")) or all(x in ss for x in ("+0x8]", "+0xa]", "+0xc]")),
      "challenge: sample_sum reads three words at +8, +0xa, +0xc (and tests the byte at +0xe)")
check("0xe]" in ss, "challenge: sample_sum tests the byte at +0xe (ok)")
check("0x28" in cc and "0x1c" in cc and "QWORD PTR [" in cc, "challenge: chunk_append asks for 0x28 bytes and limits the data to 0x1c = 28")
check(all(x in cd for x in ("0x52", "0x57", "0x44")), "challenge: cmd_cost switches on 'R' (0x52), 'W' (0x57) and 'D' (0x44)")
r = sh("out/inventory").stdout
check(r.split("\n")[:3] == ["sample_sum 13", "chunks 3 used 20", "cost 345"], "challenge: inventory prints sample_sum 13, chunks 3 used 20, cost 345")

# ---- doc: bit-fields
d = tempfile.mkdtemp()
subprocess.run(f"gcc -g -o {d}/bf {HERE}/doc1-bitfield.c", shell=True, check=True)
o = gdb(f"{d}/bf", "ptype /o struct flags")
check("0: 0" in o and "0: 3" in o and "1: 0" in o and "4-bit hole" in o and "total size (bytes):    8" in o, "doc: ptype /o prints bit-fields as BYTE: BIT, with a 4-bit hole and total size 8")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
