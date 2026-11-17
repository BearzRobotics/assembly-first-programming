#!/usr/bin/env python3
"""check_ch15.py - re-derive the Chapter 15 solutions from the samples (run `make` in chapters/15-pe-coff-internals first)."""
import os
import re
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "15-pe-coff-internals")
os.chdir(CH)
sys.path.insert(0, CH)
import pedump  # noqa: E402

bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, **k)
    return r.stdout + r.stderr


W = pedump.PE("out/widget.dll")
P = pedump.PE("out/pedemo.exe")

# ex1
text = [s for s in W.sections if s["name"] == ".text"][0]
check(text["va"] == 0x1000 and text["rptr"] == 0x600 and W.off(0x1310) == 0x910 and W.d[0x910:0x914] == bytes.fromhex("8d0411c3"), "ex1: widget_add is at file offset 0x910: 8d 04 11 c3")
d = run("x86_64-w64-mingw32-objdump", "-d", "-M", "intel", "--start-address=0x180001310", "--stop-address=0x180001314", "out/widget.dll")
check("lea    eax,[rcx+rdx*1]" in d and "ret" in d, "ex1: lea eax,[rcx+rdx*1]; ret")
# ex2
k = [m for m in P.imports() if m["dll"] == "KERNEL32.dll"][0]
i = [f[1] for f in k["funcs"]].index("WriteFile")
check(i == 16 and len(k["funcs"]) == 17 and k["ilt"] + 8 * i == 0xe0e8 and k["iat"] + 8 * i == 0xe2a8 and P.off(0xe2a8) == 0x9ea8, "ex2: WriteFile ILT slot 0xe0e8, IAT slot 0xe2a8 = file offset 0x9ea8")
dis = run("x86_64-w64-mingw32-objdump", "-d", "-M", "intel", "--disassemble=main", "out/pedemo.exe")
check("# 14000e2a8 <__imp_WriteFile>" in dis and "call   rsi" in dis, "ex2: main loads the slot 0x14000e2a8 into rsi and calls it")
hn = P.u64(0xe2a8)
check(P.u16(hn) == 1608 and P.str(hn + 2) == "WriteFile", "ex2: the slot holds the RVA of the hint/name entry (hint 1608, WriteFile)")
# ex3
o = run(sys.executable, "-I", os.path.join(HERE, "ex3-export-walk.py"), "out/widget.dll").splitlines()
expect = ["export directory at RVA 0x8000 (file offset 0x2800), size 0xa2",
          "DLL name 'widget.dll', ordinal base 1, 7 functions, 3 names",
          "AddressOfFunctions 0x8028, AddressOfNames 0x8044, AddressOfNameOrdinals 0x8050",
          "names (sorted): widget_add, widget_name, widget_sleep",
          "by name: widget_name is name #1, ordinal-array value 1, so ordinal 2, address RVA 0x1314",
          "by ordinal: 7 - base 1 = index 6, address RVA 0x133d; its name: none",
          "  address table [0] (ordinal 1): RVA 0x1310", "  address table [1] (ordinal 2): RVA 0x1314",
          "  address table [2] (ordinal 3): forwarder 'KERNEL32.Sleep'", "  address table [3] (ordinal 4): empty",
          "  address table [4] (ordinal 5): empty", "  address table [5] (ordinal 6): empty", "  address table [6] (ordinal 7): RVA 0x133d"]
check(o == expect, "ex3: the export walk prints the expected lines")
check(W.u32(0x8028 + 8) == 0x8078 and 0x8000 <= 0x8078 < 0x80a2, "ex3: the forwarder's RVA 0x8078 lies inside the export directory")
# ex4
o = run(sys.executable, "-I", os.path.join(HERE, "ex4-reloc-check.py"), "out/widget.dll").splitlines()
check(o == ["31 DIR64 relocations, 31 of them hold an address inside [0x180000000, 0x18001f000)",
            "the entry at RVA 0x4020 holds 0x180004000; loaded at 0x7ffa00000000 it would hold 0x7ffa00004000"], "ex4: 31 relocations inside the image; the new value is 0x7ffa00004000")
check(0x7ffa00000000 - 0x180000000 == 0x7ff880000000, "ex4: the delta is 0x7ff880000000")
# ex5
res = {tuple(r["path"]): r for r in P.resources()}
check(res[(10, 1, 1033)]["data"].rstrip(b"\0") == b"config=alpha;mode=fast" and len(res[(10, 1, 1033)]["data"]) == 23, "ex5: the RCDATA")
st = run("strings", "-el", "-t", "x", "out/pedemo.exe")
m = re.search(r"\s*([0-9a-f]+) Example Workshop", st)
rs = [s for s in P.sections if s["name"] == ".rsrc"][0]
check(m is not None and rs["rptr"] <= int(m.group(1), 16) < rs["rptr"] + rs["rsize"] and rs["rptr"] == 0xa600 and rs["rsize"] == 0x400, "ex5: strings -el finds 'Example Workshop' inside .rsrc")
# ex6
C = pedump.PE("out/pedemo_cv.exe")
names = [s["name"] for s in C.sections]
check(P.dirs[6] == (0, 0) and C.dirs[6][0] != 0 and ".buildid" in names and ".buildid" not in [s["name"] for s in P.sections] and (P.nsections, C.nsections) == (19, 17), "ex6: the debug directory, .buildid and the section counts")
bid = [s for s in C.sections if s["name"] == ".buildid"][0]
check(bid["va"] <= C.dirs[6][0] < bid["va"] + bid["vsize"] and C.d[C.off(C.debug()[0]["rva"]):][:4] == b"RSDS", "ex6: the debug directory and the RSDS record are inside .buildid")
check(C.debug()[0]["guid"][16:] == b"LLD PDB.".hex(), "ex6: the last eight bytes of lld's GUID read 'LLD PDB.'")
# challenge
M = pedump.PE("out/mystery.dll")
K = open("samples/mystery.c").read()
check(M.image_base == 0x10000000 and M.dllchars == 0x100 and W.dllchars == 0x160 and len(M.relocs()) == 28 and sum(1 for _, t in M.relocs() if t == 10) == 28, "challenge 1: base 0x10000000, NX_COMPAT only, 28 relocation entries (all DIR64)")
e = M.exports()
rows = [(x["ordinal"], x["name"], x["forwarder"], x["rva"]) for x in e["funcs"]]
check(e["base"] == 1 and e["nfunc"] == 20 and e["nnames"] == 4 and rows == [(1, "mx_init", None, 0x1310), (2, "mx_run", None, 0x1316), (3, "mx_lock", "KERNEL32.EnterCriticalSection", rows[2][3]),
                                                                           (4, "mx_wait", "KERNEL32.Sleep", rows[3][3]), (20, None, None, 0x1323)], "challenge 2: exports")
imps = {m["dll"]: m["funcs"] for m in M.imports()}
check(list(imps) == ["KERNEL32.dll", "msvcrt.dll", "USER32.dll"] and len(imps["KERNEL32.dll"]) == 9 and len(imps["msvcrt.dll"]) == 14 and [f[1] for f in imps["USER32.dll"]] == ["MessageBoxA"], "challenge 3: imports (9, 14, MessageBoxA)")
u = [m for m in M.imports() if m["dll"] == "USER32.dll"][0]
slot = u["iat"]
t = [s for s in M.sections if s["name"] == ".text"][0]
code = M.d[t["rptr"]:t["rptr"] + t["vsize"]]
refs = []
for i in range(len(code) - 6):
    if code[i:i + 2] in (b"\xff\x25", b"\xff\x15") and t["va"] + i + 6 + struct.unpack_from("<i", code, i + 2)[0] == slot:
        refs.append((t["va"] + i, code[i + 1]))
dllmain = int(re.search(r"([0-9a-f]+) T DllMain\b", run("x86_64-w64-mingw32-nm", "out/mystery_key.dll")).group(1), 16) - M.image_base
callers = [t["va"] + i for i in range(len(code) - 5) if code[i] == 0xe8 and t["va"] + i + 5 + struct.unpack_from("<i", code, i + 1)[0] == 0x1360]
check(refs == [(0x1358, 0x15), (0x1360, 0x25)] and dllmain == 0x1329 and dllmain <= 0x1358 < dllmain + 0x40 and callers == [],
      "challenge 3: two references to the MessageBoxA slot: a call at 0x1358 inside DllMain (0x1329) and an unused thunk at 0x1360 that nobody calls")
check("0x99" in K and "reason == 0x99" in K, "challenge 3: the key calls it only for reason 0x99")
cfg = [s for s in M.sections if s["name"] == ".cfg"][0]
check(cfg["va"] == 0x5000 and cfg["rsize"] == 0x200 and M.d[cfg["rptr"]:cfg["rptr"] + 31] == b"endpoint=10.0.0.7:9000;retry=3\0"[:31], "challenge 4: .cfg holds the endpoint string")
check(len(M.sections) == 12 and [s["name"] for s in M.sections if s["name"] not in (".text", ".data", ".rdata", ".pdata", ".xdata", ".bss", ".edata", ".idata", ".tls", ".rsrc", ".reloc")] == [".cfg"], "challenge 4: 12 sections, .cfg the only non-standard one")
rr = {tuple(r["path"]): r for r in M.resources()}
check(run(sys.executable, "-I", "pedump.py", "out/mystery.dll", "rstrings").strip() == "string 5: license: community edition"
      and dict(pedump.version_strings(rr[(16, 1, 1033)]["data"])) == {"FileDescription": "Mystery plugin", "OriginalFilename": "mystery.dll", "ProductName": "Plugin Kit", "LegalCopyright": "none"}, "challenge 5: resources")
check(M.entry == 0x1200 and M.section_of(M.entry)["name"] == ".text", "challenge 6: entry point 0x1200 in .text")
keyx = run("x86_64-w64-mingw32-nm", "out/mystery_key.dll")
check("DllMainCRTStartup" in keyx and re.search(r"0*1200 T DllMainCRTStartup", keyx.replace("0000000010001200", "1200")) is not None and "T mx_hidden" in keyx, "challenge 6: the key: 0x1200 is DllMainCRTStartup, mx_hidden exists")
# doc
check(all(P.off(r) == r - [s for s in P.sections if s["va"] <= r < s["va"] + s["vsize"]][0]["va"] + [s for s in P.sections if s["va"] <= r < s["va"] + s["vsize"]][0]["rptr"] for r in (0x1480, 0x9100, 0xa068, 0xe250, 0x10170)), "doc1: the offset formula holds for five RVAs of pedemo.exe")
check({t for _, t in W.relocs()} == {10, 0} and {t for _, t in M.relocs()} == {10}, "doc2: widget.dll has types 10 and 0, mystery.dll only type 10")
for f in ("out/widget.dll", "out/mystery.dll"):
    q = pedump.PE(f)
    rva, size = q.dirs[5]
    pos, sizes = 0, []
    while pos < size:
        _, blk = struct.unpack_from("<II", q.d, q.off(rva + pos))
        sizes.append(blk)
        pos += blk
    check(all(b % 4 == 0 for b in sizes), f"doc2: every block of {f} is a multiple of 4 bytes ({len(sizes)} blocks)")
check(pedump.names(W.dllchars, pedump.DLLCHARS) == ["HIGH_ENTROPY_VA", "DYNAMIC_BASE", "NX_COMPAT"] and pedump.names(M.dllchars, pedump.DLLCHARS) == ["NX_COMPAT"], "doc3: widget.dll has three flags, mystery.dll only NX_COMPAT")

print("FAIL" if bad else "pass")
sys.exit(1 if bad else 0)
