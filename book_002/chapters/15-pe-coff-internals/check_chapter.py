#!/usr/bin/env python3
"""check_chapter.py - the tests of Chapter 15 itself (run `make` first): pedump.py against llvm-readobj and objdump, and the facts the text states."""
import os
import re
import shutil
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
import pedump  # noqa: E402

bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **k):
    r = subprocess.run(cmd, capture_output=True, text=True, **k)
    return r.stdout + r.stderr


FILES = ["out/pedemo.exe", "out/pedemo_cv.exe", "out/widget.dll", "out/mystery.dll", "out/mystery_key.dll"]

# 1. pedump agrees with llvm-readobj
for f in FILES:
    p = pedump.PE(f)
    h = run("llvm-readobj", "--file-headers", f)
    g = lambda label: int(re.search(label + r":\s+(0x[0-9A-Fa-f]+|\d+)", h).group(1), 0)
    check(p.nsections == g("SectionCount") and p.entry == g("AddressOfEntryPoint") and p.image_base == g("ImageBase")
          and p.size_of_image == g("SizeOfImage") and p.size_of_headers == g("SizeOfHeaders") and p.section_align == g("SectionAlignment")
          and p.file_align == g("FileAlignment"), f"{f}: header fields agree with llvm-readobj --file-headers")
    # sections
    want = re.findall(r"Name: (\S+) \(.*?\)\n\s+VirtualSize: (0x[0-9A-F]+)\n\s+VirtualAddress: (0x[0-9A-F]+)\n\s+RawDataSize: (\d+)\n\s+PointerToRawData: (0x[0-9A-F]+)",
                      run("llvm-readobj", "--sections", f))
    want = [(n, int(a, 16), int(b, 16), int(c), int(d, 16)) for n, a, b, c, d in want]
    got = [(s["name"], s["vsize"], s["va"], s["rsize"], s["rptr"]) for s in p.sections]
    check(want == got, f"{f}: {len(got)} sections agree with llvm-readobj --sections")
    # imports
    txt = run("llvm-readobj", "--coff-imports", f)
    want = []
    for blk in re.findall(r"Import \{\n(.*?)\n\}", txt, re.S):
        dll = re.search(r"Name: (\S+)", blk).group(1)
        want.append((dll, [re.match(r"Symbol: (\S+) \((\d+)\)", l.strip()).groups() for l in blk.splitlines() if l.strip().startswith("Symbol:")]))
    got = [(m["dll"], [(fn[1], str(fn[0])) for fn in m["funcs"]]) for m in p.imports()]
    check(want == got, f"{f}: imports agree with llvm-readobj --coff-imports ({sum(len(x[1]) for x in got)} functions in {len(got)} DLLs)")
    # exports
    e = p.exports()
    if e:
        want = []
        for blk in re.findall(r"Export \{\n(.*?)\n\}", run("llvm-readobj", "--coff-exports", f), re.S):
            o = int(re.search(r"Ordinal: (\d+)", blk).group(1))
            nm = re.search(r"Name: (.*)", blk).group(1).strip()
            fw = re.search(r"ForwardedTo: (\S+)", blk)
            rva = re.search(r"RVA: (0x[0-9A-F]+)", blk)
            if fw:
                want.append((o, nm, fw.group(1), None))
            elif rva and int(rva.group(1), 16):
                want.append((o, nm, None, int(rva.group(1), 16)))
        got = [(x["ordinal"], x["name"] or "", x["forwarder"], None if x["forwarder"] else x["rva"]) for x in e["funcs"]]
        check(want == got, f"{f}: exports agree with llvm-readobj --coff-exports ({len(got)} entries)")
    else:
        check("Export {" not in run("llvm-readobj", "--coff-exports", f), f"{f}: no exports in either tool")
    # base relocations
    want = [(int(a, 16), {"DIR64": 10, "ABSOLUTE": 0}[t]) for t, a in re.findall(r"Type: (\w+)\n\s+Address: (0x[0-9A-F]+)", run("llvm-readobj", "--coff-basereloc", f))]
    check(want == p.relocs(), f"{f}: {len(want)} base relocations agree with llvm-readobj --coff-basereloc")
    # resources
    n = re.search(r"Total Number of Resources: (\d+)", run("llvm-readobj", "--coff-resources", f))
    check((int(n.group(1)) if n else 0) == len(p.resources()), f"{f}: {len(p.resources())} resources")

# 2. rva <-> offset: pedump.off against objdump -s
for f, rva in (("out/widget.dll", 0x1310), ("out/widget.dll", 0x4020), ("out/pedemo.exe", 0xe250), ("out/pedemo.exe", 0xe450), ("out/pedemo.exe", 0x10170)):
    p = pedump.PE(f)
    off = p.off(rva)
    va = p.image_base + rva
    o = run("x86_64-w64-mingw32-objdump", "-s", f"--start-address={va:#x}", f"--stop-address={va + 8:#x}", f)
    m = re.search(rf"^ {va:x} ((?:[0-9a-f]{{8}} ?){{1,2}})", o, re.M)
    mine = p.d[off:off + 8].hex()
    check(m is not None and m.group(1).replace(" ", "")[:len(mine)] == mine[:len(m.group(1).replace(" ", ""))], f"{f}: RVA {rva:#x} is file offset {off:#x} (the bytes there match objdump)")

# 3. the DOS header and the stub
d = open("out/pedemo.exe", "rb").read()
check(d[:2] == b"MZ" and struct.unpack_from("<I", d, 0x3c)[0] == 0x80 and d[0x80:0x84] == b"PE\0\0" and b"This program cannot be run in DOS mode." in d[:0x80] and b"Rich" not in d[:0x200], "DOS header, e_lfanew 0x80, the stub text, no Rich header")
w = pedump.PE("out/pedemo.exe")
check((w.machine, w.nsections, w.timestamp, w.symtab, w.nsyms, w.optsize, w.characteristics) == (0x8664, 19, 0, 0x37800, 0x857, 240, 0x26), "the COFF header of section 15.3")

# 4. imports and the IAT of 15.6
imps = w.imports()
k = [m for m in imps if m["dll"] == "KERNEL32.dll"][0]
names = [f[1] for f in k["funcs"]]
slot = k["iat"] + 8 * names.index("GetStdHandle")
check([m["dll"] for m in imps] == ["KERNEL32.dll", "msvcrt.dll", "USER32.dll", "widget.dll"] and len(names) == 17 and slot == 0xe250 and w.off(slot) == 0x9e50, "imports: four DLLs, 17 from KERNEL32, GetStdHandle's slot is RVA 0xe250 = file offset 0x9e50")
check(w.u64(slot) == 0xe44e and w.u16(0xe44e) == 768 and w.str(0xe450) == "GetStdHandle", "in the file the IAT slot holds the RVA of the hint/name entry (hint 768, GetStdHandle)")
dis = run("x86_64-w64-mingw32-objdump", "-d", "-M", "intel", "--disassemble=main", "out/pedemo.exe")
check("call   QWORD PTR [rip+0xcdb9]        # 14000e250 <__imp_GetStdHandle>" in dis, "main calls through the IAT slot 0x14000e250 (__imp_GetStdHandle)")
check([x for x in imps if x["dll"] == "widget.dll"][0]["funcs"] == [(0, "widget_add"), (1, "widget_name")], "widget.dll is imported by name: widget_add, widget_name (and not widget_secret)")

# 5. exports of widget.dll
e = pedump.PE("out/widget.dll").exports()
check(e["base"] == 1 and e["nfunc"] == 7 and e["nnames"] == 3
      and [(x["ordinal"], x["name"], x["forwarder"]) for x in e["funcs"]] == [(1, "widget_add", None), (2, "widget_name", None), (3, "widget_sleep", "KERNEL32.Sleep"), (7, None, None)],
      "widget.dll: 7 slots, 3 names; ordinals 1, 2, 3 (forwarder to KERNEL32.Sleep) and 7 (no name)")

# 6. relocations of 15.8
wd = pedump.PE("out/widget.dll")
r = wd.relocs()
check(len(r) == 32 and sum(1 for _, t in r if t == 10) == 31 and r[-1] == (0x4000, 0) and (0x4020, 10) in r and (0x4028, 10) in r and (0x4030, 10) in r, "widget.dll: 31 DIR64 entries and one padding entry; names[] at 0x4020, 0x4028, 0x4030")
vals = [struct.unpack_from("<Q", wd.d, wd.off(rva))[0] for rva in (0x4020, 0x4028, 0x4030)]
strs = [wd.str(v - wd.image_base) for v in vals]
check(vals == [0x180004000, 0x180004006, 0x18000400e] and strs == ["anvil", "bellows", "chisel"], "the three entries hold ImageBase + RVA of anvil, bellows, chisel")
check(all(wd.image_base <= struct.unpack_from("<Q", wd.d, wd.off(rva))[0] < wd.image_base + wd.size_of_image for rva, t in r if t == 10), "every DIR64 target holds an address inside the image")

# 7. resources, 15.9
res = w.resources()
check([(x["path"], x["size"]) for x in res] == [([6, 1, 1033], 136), ([10, 1, 1033], 23), ([16, 1, 1033], 456)], "pedemo.exe: three resources")
check(run(sys.executable, "-I", "pedump.py", "out/pedemo.exe", "rstrings").splitlines() == ["string 1: pedemo resource string one", "string 2: pedemo resource string two"], "pedemo.exe: strings 1 and 2")
check([x for x in res if x["path"][0] == 10][0]["data"] == b"config=alpha;mode=fast\0", "pedemo.exe: the RCDATA is config=alpha;mode=fast")
vi = dict(pedump.version_strings([x for x in res if x["path"][0] == 16][0]["data"]))
check(vi == {"CompanyName": "Example Workshop", "FileDescription": "Chapter 15 demo", "FileVersion": "1.2.3.4", "ProductName": "pedemo"}, "pedemo.exe: the version strings")
check("File version" not in run("strings", "-el", "out/pedemo.exe") and "Example Workshop" in run("strings", "-el", "out/pedemo.exe") and "Example Workshop" not in run("strings", "out/pedemo.exe"), "the version strings are UTF-16: strings -el finds them, strings does not")

# 8. debug information, 15.11
cv = pedump.PE("out/pedemo_cv.exe")
check(w.debug() == [] and any(s["name"] == ".debug_info" for s in w.sections), "pedemo.exe: DWARF sections and no debug directory")
raw = open("out/pedemo.exe", "rb").read()
sh = w.opt + w.optsize
check(any(raw[sh + 40 * i: sh + 40 * i + 8].startswith(b"/19") for i in range(w.nsections)) and ".debug_info" in [s["name"] for s in w.sections], "the section named /19 is .debug_info")
dbg = cv.debug()
check(len(dbg) == 1 and dbg[0]["type"] == 2 and dbg[0]["path"].endswith("/pedemo_cv.pdb") and dbg[0]["age"] == 1, "pedemo_cv.exe: one CodeView entry naming pedemo_cv.pdb, age 1")
guid_exe = re.search(r"PDBGUID: \{(.*)\}", run("llvm-readobj", "--coff-debug-directory", "out/pedemo_cv.exe")).group(1)
guid_pdb = re.search(r"GUID: \{(.*)\}", run("llvm-pdbutil", "dump", "-summary", "out/pedemo_cv.pdb")).group(1)
check(guid_exe == guid_pdb, "the GUID of the executable is the GUID of the PDB")
b = struct.unpack("<IHH8B", bytes.fromhex(dbg[0]["guid"]))
fmt = "{:08X}-{:04X}-{:04X}-{:02X}{:02X}-{:02X}{:02X}{:02X}{:02X}{:02X}{:02X}".format(*b)
check(fmt == guid_exe, "pedump's raw GUID bytes, formatted as a Windows GUID, are the same")

# 9. the DLL of 15.12
check("DLL" in pedump.names(wd.characteristics, pedump.CHARS) and wd.entry == 0x1200 and wd.image_base == 0x180000000 and wd.dllchars == 0x160, "widget.dll: DLL flag, entry 0x1200, base 0x180000000, DllCharacteristics 0x160")

# 10. under Wine (compatibility layer only): the programs run
if shutil.which("wine"):
    env = dict(os.environ, WINEDEBUG="-all", WINEDLLOVERRIDES="winex11.drv=;winewayland.drv=;winemenubuilder.exe=d")
    env.pop("DISPLAY", None)                       # headless: no Wine window may take the focus
    env.pop("WAYLAND_DISPLAY", None)
    for exe in ("out/pedemo.exe", "out/pedemo_cv.exe"):
        o = subprocess.run(["wine", exe], capture_output=True, text=True, env=env, timeout=240).stdout.replace("\r", "")
        check(o.splitlines() == ["pedemo 1.0", "widget_add(2, 3) = 5, widget_name(1) = bellows", "ordinal 7 = 42", "pedemo resource string one, table[2] = 30"], f"wine {exe}: prints the four expected lines")
else:
    print("skip  wine is not installed: the programs were not run")

# 11. the transcripts of section 15.14 (collected on a Windows 11 machine by vm/collect.sh; `make test` does not need the machine):
#     they must agree with the files, and with each other
def T(name):
    return open(os.path.join("vm", name), encoding="utf-8").read()

pe, wd, my, mk = (pedump.PE(f) for f in ("out/pedemo.exe", "out/widget.dll", "out/mystery.dll", "out/mystery_key.dll"))
check(T("windows-version.txt").startswith("Microsoft Windows [Version 10.0.22631"), "vm: the transcripts come from Windows 11 build 10.0.22631")
check(T("pedemo-windows.txt").splitlines() == ["pedemo 1.0", "widget_add(2, 3) = 5, widget_name(1) = bellows", "ordinal 7 = 42", "pedemo resource string one, table[2] = 30"],
      "vm: pedemo.exe printed the four expected lines on Windows")
moved = dict(re.findall(r"MOVED (\S+) dynamicbase=\d moved=(\w+)", T("probe.txt")))
flags = {n: bool(p.dllchars & 0x40) for n, p in (("widget.dll", wd), ("mystery.dll", my), ("mystery_key.dll", mk), ("pedemo.exe", pe))}
check(re.findall(r"MOVED (\S+) dynamicbase=(\d)", T("probe.txt")) == [(n, str(int(f))) for n, f in flags.items()], "vm: the DYNAMIC_BASE flags in probe.txt are the files' flags")
check(moved == {"widget.dll": "yes", "mystery.dll": "no", "mystery_key.dll": "yes", "pedemo.exe": "yes"}, "vm: ASLR images moved; the first fixed-base image kept its base; the second, with the same base, was relocated")
check(my.image_base == mk.image_base == 0x10000000 and my.dirs[5][0] and mk.dirs[5][0], "vm: mystery.dll and mystery_key.dll share the preferred base 0x10000000 and both carry relocations")
bases = {m[0]: (int(m[1], 16), int(m[2], 16)) for m in re.findall(r"BASE (\S+) preferred=(0x[0-9a-f]+) loaded=(0x[0-9a-f]+)", T("probe-bases.txt"))}
check({n: v[0] for n, v in bases.items()} == {"widget.dll": wd.image_base, "mystery.dll": my.image_base, "mystery_key.dll": mk.image_base, "pedemo.exe": pe.image_base},
      "vm: the preferred bases printed on Windows are the ImageBase fields of the files")
check(bases["mystery.dll"][1] == 0x10000000 and bases["widget.dll"][1] != bases["widget.dll"][0], "vm: loaded bases: mystery.dll at its preferred address, widget.dll elsewhere")
check("FORWARD widget_sleep -> KERNEL32.DLL ; kernel32!Sleep -> KERNEL32.DLL ; same address: yes" in T("probe.txt") and "ORDINAL 7 = 42 ; by name: not found" in T("probe.txt"),
      "vm: the forwarder resolves to kernel32!Sleep; ordinal 7 answers 42 and has no name")
iat = [s for im in pe.imports() if im["dll"].lower() == "kernel32.dll" for s in [im["iat"] + 8 * i for i, f in enumerate(im["funcs"]) if f[1] == "GetStdHandle"]]
cdb = T("cdb-iat.txt")
check(iat == [0xe250] and re.search(r"dq pedemo\+0xe250 L1\n[0-9a-f`]+e250  ", cdb) and "KERNEL32!GetStdHandle" in cdb, "vm: the IAT slot of GetStdHandle is at RVA 0xe250 (from pedump) and cdb found the loaded address of KERNEL32!GetStdHandle there")
hx = lambda label: int(re.search(r"^\s*([0-9A-Fa-f]+)\s+" + label, cdb, re.M).group(1), 16)
check((hx("number of sections"), hx("address of entry point"), hx("DLL characteristics"), hx("checksum")) == (pe.nsections, pe.entry, pe.dllchars, pe.checksum),
      "vm: the header cdb printed (sections, entry, DllCharacteristics, checksum) is the header of the file")
check("private pdb symbols" in T("pdb-match.txt") and "mismatched pdb" in T("pdb-mismatch.txt") and "(no symbols)" in T("pdb-mismatch.txt"), "vm: cdb accepted the matching PDB and refused the other build's PDB")
check("(pdb symbols)" in T("cdb-symsrv.txt") and "GetStdHandleStub" in T("cdb-symsrv.txt"), "vm: the symbol server gave kernel32's PDB; the public name is GetStdHandleStub")
ps, ex, rich, dirs = T("kernel32-powershell.txt"), T("kernel32-exports.txt"), T("kernel32-rich.txt"), T("kernel32-dirs.txt")
fw = [int(x) for x in re.findall(r"^(\d+) to ", ex, re.M)]
check("EXPORTS total: 1671" in ps and "1671 functions, 1671 names" in ex and "FORWARDERS: 206" in ps and "206 forwarders" in ex and sum(fw) == 206, "vm: kernel32.dll: 1,671 exports and 206 forwarders, in both tools; the three target counts add up")
check("'Rich' marker at 0xd8" in ps and "'Rich' marker at 0xd8" in rich and "9 entries" in rich, "vm: both readers find the Rich header of kernel32.dll at 0xd8")
check(all(x in run("python3", "-I", "richhdr.py", f) for x, f in (("no Rich header", "out/pedemo.exe"), ("no Rich header", "out/mystery.dll"), ("no Rich header", "out/msvc/hello_msvc.exe"))), "richhdr.py: MinGW and lld outputs have no Rich header")
check("0x4160" in ps and "GUARD_CF" in ps and "SECURITY" in dirs and "LOAD_CONFIG" in dirs and "SIGNATURE Status=Valid" in ps, "vm: kernel32.dll: DllCharacteristics 0x4160 with GUARD_CF, a security and a load-config directory, signature Valid")
check("2001 functions, 478 names" in T("shell32-exports.txt"), "vm: shell32.dll exports 2,001 functions and 478 names (ordinal-only exports exist)")
hl = re.search(r"hello from clang, lld-link, msvc target", T("hello-vm.txt")) is not None
cmp_ = T("hello-compare.txt")
lin = run("llvm-readobj", "--file-headers", "out/msvc/hello_msvc.exe")
check(hl and "ImportTableRVA: 0x20E4" in cmp_ and "ImportTableRVA: 0x2098" in cmp_ and re.search(r"ImportTableRVA: (0x[0-9A-F]+)", lin).group(1) == "0x20E4",
      "vm: the Windows build of hello_msvc.c ran; the Linux build has the import table at 0x20E4, the Windows build at 0x2098")
check(os.path.exists("vm/collect.sh") and os.path.exists("samples/vm/probe.c"), "vm: the collection script and the sources of the probe are in the repository")

print("FAIL" if bad else "pass")
sys.exit(1 if bad else 0)
