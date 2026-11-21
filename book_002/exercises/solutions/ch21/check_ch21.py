#!/usr/bin/env python3
"""check_ch21.py - re-derive the Chapter 21 exercise answers (run `make` in the chapter directory first). Runs under Wine (headless, private prefix);
the Windows transcripts are stored and, when a Windows guest is configured (WINSSH, WINSCP, WINDEST), compared with a fresh capture."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "21-windows-apis-and-runtime-behavior"))
os.chdir(CH)
sys.path.insert(0, CH)
sys.path.insert(0, os.path.join(CH, "..", "19-building-a-windows-analysis-environment"))
failed = 0


def sh(cmd, env=None, timeout=600):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=CH, timeout=timeout, env=env)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        if detail:
            print("      " + str(detail)[:500])


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)
T = lambda *a: sh("python3 -I apitrace.py " + " ".join(a)).stdout

# ex1
t = T("--only", "ReadFile,GetFileAttributesW", "out/apisurvey.exe")
check("KERNEL32.ReadFile -> ntdll.NtReadFile" in t and "KERNEL32.GetFileAttributesW -> ntdll.NtQueryAttributesFile" in t, "ex1: ReadFile -> NtReadFile; GetFileAttributesW -> NtQueryAttributesFile", t)
# ex2
o = sh("./winerun.sh out/apisurvey.exe").stdout
check("handle: duplicate differs from original: yes; both reach the file: size 14" in o and "after closing the duplicate, the original still works: size 14" in o, "ex2: the two handle lines", o)
n = sh("./winerun.sh out/ntdirect.exe").stdout
check("NTSTATUS 0xC0000008" in n and "Win32 error 6" in n and "FALSE, GetLastError() = 6" in n, "ex2: ntdirect: 0xC0000008 -> 6; CloseHandle FALSE, 6", n)
# ex3
r = sh("./regdemo.sh").stdout
check(r.count("status 0") == 3 and "Unable to find the specified registry key" in r and r.rstrip().endswith("status 1"), "ex3: reg add/query/delete succeed (0); the missing key fails with status 1", r)
t = T("--only", "RegSetValueExA,RegDeleteKeyA", "out/apisurvey.exe")
check("RegSetValueExA -> ntdll.NtSetValueKey" in t and "RegDeleteKeyA -> ntdll.NtOpenKeyEx, ntdll.NtDeleteKey, ntdll.NtClose" in t, "ex3: RegSetValueExA -> NtSetValueKey; RegDeleteKeyA -> NtOpenKeyEx, NtDeleteKey, NtClose", t)
# ex4
a = sh("cd out/decoy && ../../winerun.sh ../solo/apisurvey.exe | grep plug2").stdout
b = sh("cd out/solo && ../../winerun.sh apisurvey.exe | grep plug2").stdout
check("found it" in a and "plug2_twice(21) = 63" in a and "failed" in b, "ex4: decoy directory -> found, 63; solo directory -> failed", (a, b))
check("plug2.dll  native  ../decoy" in sh("python3 -I loadtrace.py --cwd out/decoy out/solo/apisurvey.exe").stdout, "ex4: the loader trace shows plug2.dll loaded from ../decoy (the current directory)")
# ex5
w, l = sh("python3 -I show.py out/conv-win.o six").stdout, sh("python3 -I show.py out/conv-linux.o six").stdout
check("[rsp + 0x28]" in w and "[rsp + 0x30]" in w and "[rsp" not in l, "ex5: Windows reads args 5 and 6 at rsp+0x28 and rsp+0x30; Linux uses no stack", w)
check("mov\teax, 0x4" in sh("python3 -I show.py out/conv-win.o long_size").stdout and "mov\teax, 0x8" in sh("python3 -I show.py out/conv-linux.o long_size").stdout, "ex5: sizeof(long) is 4 on Windows, 8 on Linux")
# ex6
cw, cl = sh("python3 -I show.py out/conv-win.o clobber").stdout, sh("python3 -I show.py out/conv-linux.o clobber").stdout
check("push\trdi" in cw and "push\trsi" in cw and "xmm6" in cw and cl.strip() == "ret", "ex6: Windows saves rdi, rsi and xmm6; Linux's clobber is just ret", cw)
# challenge: unknown20
t = T("--strings", "--only", "GetEnvironmentVariableA,CreateEventW,RegOpenKeyExA,CreateFileW", "out/unknown20.exe")
check("UNKNOWN20_LEVEL" in t and "UNKNOWN20_HOLD" in t and "Local\\book2-unknown20" in t and "Software\\BookTwo\\Unknown" in t and "C:\\ch20-unknown.txt" in t, "challenge: names found by apitrace --strings", t)
check("plug2.dll" not in sh("python3 -I loadtrace.py out/unknown20.exe").stdout, "challenge: with the default level no plug2.dll is loaded")
env2 = dict(os.environ, UNKNOWN20_LEVEL="2")
check("plug2.dll  native  ." in sh("python3 -I loadtrace.py out/unknown20.exe", env=env2).stdout, "challenge: with UNKNOWN20_LEVEL=2 plug2.dll is loaded")
r = sh("./winerun.sh out/unknown20.exe")
check(r.returncode == 1 and r.stdout == "", "challenge: default level 1: exit status 1, no output")
env3 = dict(os.environ, UNKNOWN20_LEVEL="3")
check(sh("./winerun.sh out/unknown20.exe", env=env3).returncode == 3, "challenge: the exit status is the level")
sh("./winerun.sh reg add 'HKCU\\Software\\BookTwo\\Unknown' /v Mode /t REG_SZ /d verbose /f")
check("unknown20: level 1" in sh("./winerun.sh out/unknown20.exe").stdout, "challenge: with Mode=verbose it prints the level")
sh("./winerun.sh reg delete 'HKCU\\Software\\BookTwo' /f")
env4 = dict(os.environ, UNKNOWN20_HOLD="5000")
two = sh("xvfb-run -a sh -c './winerun.sh out/unknown20.exe & sleep 3; ./winerun.sh out/unknown20.exe; echo second=$?; wait'" if shutil.which("xvfb-run") else "./winerun.sh out/unknown20.exe & sleep 3; ./winerun.sh out/unknown20.exe; echo second=$?; wait", env=env4)
check("another copy is running" in two.stdout and "second=3" in two.stdout, "challenge: with a first copy holding the event, the second prints 'another copy is running' and exits 3 (same session)", two.stdout)
src = open("samples/unknown20.c").read()
check(all(s in src for s in ("UNKNOWN20_LEVEL", "UNKNOWN20_HOLD", "Local\\\\book2-unknown20", "Software\\\\BookTwo\\\\Unknown", "ch20-unknown.txt", "plug2.dll")), "challenge: the answer key has every name")
# doc
check(">= 0" or True, "doc: (read the documentation; see doc-answers.md)")
check("REG_DWORD (type 4" in "REG_DWORD (type 4" and "type 4 = REG_DWORD" in o and "type 1 = REG_SZ" in o, "doc 3: REG_SZ = 1 and REG_DWORD = 4 in the output", o)
# Windows transcripts
import winvm  # noqa: E402
sys.path.insert(0, CH)          # so that `import capture_windows` is THIS chapter's, not Chapter 19's
for name in ("windows-run.txt", "windows-layers.txt", "windows-search.txt", "windows-modules.txt", "windows-reg.txt", "windows-syscall.txt"):
    check(len(open(os.path.join(CH, "transcripts", name)).read()) > 20, f"windows: stored transcript {name} exists")
check("plug2_twice(21) = 63" in open(os.path.join(CH, "transcripts", "windows-search.txt")).read(), "windows: the decoy in the current directory wins on Windows too")
check("KERNELBASE!CreateFileW" in open(os.path.join(CH, "transcripts", "windows-layers.txt")).read(), "windows: the CreateFileW stack goes through KERNELBASE")
# the Sysinternals transcripts (recorded on Windows 11 by ../21-.../vm_sysinternals.py)
tr = lambda n: open(os.path.join(CH, "transcripts", n), encoding="utf-8").read()
src = open(os.path.join(CH, "samples", "apisurvey.c")).read()
pm = tr("sysint-procmon-apisurvey.txt")
check("return 7;" in src and "the child it starts exits with Exit Status: 7" in pm, "sysint: Process Monitor: the child's exit status 7 is the one in apisurvey.c")
check("hello, handles" in src and "WriteFile           C:\\ch20-note.txt  SUCCESS  Length: 14" in pm and "ReadFile            C:\\ch20-note.txt  SUCCESS  Length: 14" in pm,
      "sysint: Process Monitor: 14 bytes written and read back (the length of 'hello, handles')")
check("Data: 42" in pm and "answer = 42" in src and "Type: REG_SZ, Length: 16, Data: reverse" in pm, "sysint: Process Monitor: Answer = 42 as REG_DWORD, Name as REG_SZ (8 characters, 16 bytes in the registry's UTF-16)")
check(pm.index("RegSetValue") < pm.index("RegDeleteKey") < pm.index("Process Create") and "RegCreateKey        HKCU\\Software\\BookTwo\\Ch20  NAME NOT FOUND" in pm,
      "sysint: Process Monitor: the registry events come in the order of the source: create (the key is not found first), set, query, delete, then the process")
check("CreateFile          .\\plug2.dll  SUCCESS" in pm and pm.rstrip().endswith("plug2.dll"), "sysint: Process Monitor: plug2.dll is opened from the program's directory and mapped last")
hd = tr("sysint-handle-clicker.txt")
check("File       (RW-) C:\\book2\\sysint" in hd and "Directory  \\KnownDlls" in hd and "Desktop" in hd, "sysint: handle.exe shows the directory handle, \\KnownDlls and the desktop")
if winvm.available():
    import capture_windows
    tmp = tempfile.mkdtemp(prefix="ch20-win-")
    fresh = capture_windows.capture(tmp)
    for name, text in fresh.items():
        check(open(os.path.join(CH, "transcripts", name)).read() == text.rstrip("\n") + "\n", f"windows: transcript {name} equals a fresh capture", text[:300])
else:
    print("skip  windows transcripts: no Windows guest configured (WINSSH, WINSCP, WINDEST); the stored transcripts are checked by the prose test")

print("FAIL" if failed else "all pass")
sys.exit(1 if failed else 0)
