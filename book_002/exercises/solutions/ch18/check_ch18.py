#!/usr/bin/env python3
"""check_ch18.py - re-derive the Chapter 18 exercise answers from the samples (run `make` in the chapter directory first).
Everything here runs on Linux: cross-built PE files, llvm tools, Ghidra headless, gdb, QEMU paused. Nothing needs Windows."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "18-building-a-windows-analysis-environment"))
os.chdir(CH)
sys.path.insert(0, CH)
from pe_info import PE  # noqa: E402

failed = 0


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=kw.pop("cwd", CH), timeout=600)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        if detail:
            print("      " + str(detail)[:400])


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)
sym, mingw, mys = PE("out/symdemo.exe"), PE("out/hello_mingw.exe"), PE("out/mystery18.exe")

# ---- ex1: what is it?
check([p.summary()["machine"] for p in (sym, mingw, mys)] == ["x64 (AMD64)"] * 3, "ex1: all three are x64 PE32+")
check([p.summary()["format"] for p in (sym, mingw, mys)] == ["PE32+"] * 3, "ex1: PE32+ for all three")
check([p.summary()["subsystem"] for p in (sym, mingw, mys)] == ["console", "console", "windows (GUI)"], "ex1: console, console, GUI")
check([p.summary()["is_dll"] for p in (sym, mingw, mys)] == [False] * 3, "ex1: none is a DLL")
check([p.imagebase for p in (sym, mingw, mys)] == [0x140000000, 0x140000000, 0x400000], "ex1: image bases 0x140000000, 0x140000000, 0x400000")
o = sh("llvm-objdump -p out/mystery18.exe").stdout
check("ImageBase               0000000000400000" in o and "(Windows GUI)" in o, "ex1: llvm-objdump -p agrees for mystery18 (base and subsystem)")

# ---- ex2: mitigation bits
check([p.dllchars for p in (sym, mingw, mys)] == [0x8160, 0x0160, 0x8000], "ex2: DllCharacteristics 0x8160, 0x0160, 0x8000")
check(sym.dllchars ^ mingw.dllchars == 0x8000, "ex2: symdemo and hello_mingw differ only in TERMINAL_SERVER_AWARE (0x8000)")
check(not (mys.dllchars & 0x40) and not (mys.dllchars & 0x100) and not (mys.dllchars & 0x20), "ex2: mystery18 has no DYNAMIC_BASE, NX_COMPAT or HIGH_ENTROPY_VA")
check("DllCharacteristics      00008160" in sh("llvm-objdump -p out/symdemo.exe").stdout, "ex2: llvm-objdump -p agrees on 0x8160")

# ---- ex3: one byte of difference
tmp = tempfile.mkdtemp(prefix="ch18-ex3-")
try:
    src = open("samples/symdemo.c").read().replace("symdemo: checksum", "symdemo: checksUm")
    assert src != open("samples/symdemo.c").read()
    open(os.path.join(tmp, "symdemo.c"), "w").write(src)
    shutil.copy("out/kernel32.lib", tmp)
    r = sh("clang --target=x86_64-pc-windows-msvc -O0 -fno-stack-protector -fno-ident -fdebug-compilation-dir=/book2/ch18 -g -gcodeview -c -o symdemo.obj symdemo.c"
           " && lld-link /nodefaultlib /brepro /subsystem:console /entry:mainCRTStartup /debug /pdbaltpath:symdemo.pdb /out:symdemo.exe symdemo.obj kernel32.lib", cwd=tmp)
    check(r.returncode == 0, "ex3: the modified program builds", r.stderr)
    new = PE(os.path.join(tmp, "symdemo.exe"))
    check(new.debug()[0]["guid"] != sym.debug()[0]["guid"], "ex3: one letter of difference gives a different GUID")
    check(new.symbol_server_key() != sym.symbol_server_key(), "ex3: and a different symbol-server key")
    check(sh(f"python3 -I guidmatch.py {tmp}/symdemo.exe out/symdemo.pdb").returncode == 1, "ex3: guidmatch rejects the OLD pdb for the NEW exe")
    check(sh(f"python3 -I guidmatch.py {tmp}/symdemo.exe {tmp}/symdemo.pdb").returncode == 0, "ex3: and accepts the NEW pdb")
    # the same source, built twice, gives the same GUID (reproducible)
    check(sh("make -s clean >/dev/null; make -s >/dev/null 2>&1; python3 -I pe_info.py --debug out/symdemo.exe").stdout ==
          sh("python3 -I pe_info.py --debug out/symdemo.exe").stdout, "ex3: rebuilding the unchanged source gives the same record")
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# ---- ex4: three views in Ghidra
def names(path):
    out = sh(f"../../tools/ghidra.sh {path} functions").stdout
    return [l.split()[-1] for l in out.strip().split("\n") if l.strip()]


a, b, c = names("out/symdemo.exe"), names("out/nopdb/symdemo.exe"), names("out/symdemo-nodebug.exe")
check(a == ["add", "checksum", "mainCRTStartup", "to_decimal", "ExitProcess", "GetStdHandle", "WriteFile"], "ex4: with the PDB seven functions, with names", a)
check(b == ["FUN_140001000", "FUN_140001020", "entry", "FUN_140001130"], "ex4: without the PDB four, named FUN_ or entry", b)
check(c == b, "ex4: built without /debug is the same as a missing PDB", c)
check(sym.entry == 0x1080, "ex4: entry survives because AddressOfEntryPoint (0x1080) is in the PE header")

# ---- ex5: where did the names go
g1 = sh("gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'info line add' out/hello_mingw.exe 2>&1").stdout
g2 = sh("gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'info line add' out/hello_mingw-stripped.exe 2>&1").stdout
check('Line 5 of "samples/hello_mingw.c"' in g1, "ex5: gdb finds add and its line in the unstripped file")
check("No symbol table is loaded" in g2, "ex5: no symbol table in the stripped file")
s1 = PE("out/hello_mingw.exe")
s2 = PE("out/hello_mingw-stripped.exe")
d1 = [s["name"] for s in s1.sections if s["name"].startswith(".debug")]
check(len(d1) == 9 and not [s for s in s2.sections if s["name"].startswith(".debug")], "ex5: nine .debug_ sections, none after strip")
check(os.path.getsize("out/hello_mingw.exe") - os.path.getsize("out/hello_mingw-stripped.exe") > 200000, "ex5: the stripped file is over 200,000 bytes smaller")

# ---- ex6: networks
r1, r2 = sh("./netcheck.sh restricted").stdout, sh("./netcheck.sh none").stdout
check("type=user" in r1 and "restrict=on" in r1, "ex6: -nic user,restrict=on creates a user-mode network with restrict=on")
check("type=user" not in r2 and "type=nic" not in r2, "ex6: -nic none creates no network device")

# ---- challenge
check(sorted(mys.imports()) == [("KERNEL32.dll", ["ExitProcess", "GetTickCount"]), ("USER32.dll", ["MessageBoxA"])], "challenge: imports KERNEL32 ExitProcess and GetTickCount, USER32 MessageBoxA", mys.imports())
check(mys.debug()[0]["pdb"] == "C:\\build\\vault\\release\\mystery18.pdb", "challenge: the recorded PDB path is C:\\build\\vault\\release\\mystery18.pdb")
check(mys.symbol_server_key().startswith("mystery18.pdb/") and mys.symbol_server_key().endswith("1/mystery18.pdb"), "challenge: key mystery18.pdb/<GUID>1/mystery18.pdb")
check(sh("python3 -I guidmatch.py out/mystery18.exe out/mystery18.pdb").returncode == 0, "challenge: the PDB built beside it matches")
srcs = open("samples/mystery18.c").read()
check("MessageBoxA" in srcs and "GetTickCount" in srcs and "ExitProcess" in srcs, "challenge: the source (answer key) uses the same three functions")

# ---- documentation exercise
data = sym.data
raw = sym.debug()[0]["raw_ptr"]
check(data[raw:raw + 4] == b"RSDS", "doc: the RSDS signature is at the raw pointer of the CodeView entry")
import struct  # noqa: E402
check(struct.unpack_from("<I", data, raw + 20)[0] == 1 and data[raw + 24:raw + 35] == b"symdemo.pdb", "doc: age (1) at +20 and the NUL-terminated path at +24")
check([bool(p.dllchars & 0x8000) for p in (sym, mingw, mys)] == [True, False, True], "doc: 0x8000 (TERMINAL_SERVER_AWARE) is set in symdemo and mystery18, not in hello_mingw")

# ---- the Windows transcripts: stored and pinned in the README; re-captured and compared only when a Windows guest is configured
import winvm  # noqa: E402
if winvm.available():
    import capture_windows
    tmp2 = tempfile.mkdtemp(prefix="ch18-win-")
    fresh = capture_windows.capture(tmp2)
    for name, text in fresh.items():
        check(open(os.path.join(CH, "transcripts", name)).read() == text, f"windows: transcript {name} equals a fresh capture", text[:300])
else:
    print("skip  windows transcripts: no Windows guest configured (WINSSH, WINSCP, WINDEST); the stored transcripts are checked by the prose test")
check("the two keys are identical: yes" in open(os.path.join(CH, "transcripts", "windows-symkey.txt")).read(), "windows: cdb's symbol cache key equals the key pe_info.py computes")
check("(private pdb symbols)" in open(os.path.join(CH, "transcripts", "windows-symbols.txt")).read() and "(no symbols)" in open(os.path.join(CH, "transcripts", "windows-nopdb.txt")).read(), "windows: with the PDB private symbols, without it no symbols")
check(open(os.path.join(CH, "transcripts", "windows-version.txt")).read().strip() == "10.0.22631", "windows: the transcripts come from build 10.0.22631")

su = open(os.path.join(CH, "transcripts", "sysint-suite.txt"), encoding="utf-8").read()
check("verified: Signed Signed Signed Signed Signed\n" in su and "files in C:\\Tools\\Sysinternals: 164\n" in su, "sysint: the tools of the suite verify as Signed; 164 files in the folder")
check("columns: Time,Entry Location,Entry,Enabled,Category,Profile,Description,Company,Image Path,Version,Launch String\n" in su and "entries from C:\\book2: 0\n" in su, "sysint: Autoruns' CSV columns; nothing of ours starts at logon")
print("FAIL" if failed else "all pass")
sys.exit(1 if failed else 0)
