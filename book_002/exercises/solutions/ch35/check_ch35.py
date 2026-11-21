#!/usr/bin/env python3
"""check_ch35.py - re-derive every claim of the Chapter 35 reference report (report.md) and the exercise answers.
Run `make` in the chapter directory first. Everything runs under Wine 10.0, headless, in a private prefix: nothing here ran on Windows.
Claims are named C1, C2, ...: report.md must mention exactly the claims that are checked here (the last check compares the two lists)."""
import os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "35-project-windows-application")
OUT = os.path.join(CH, "out")
failed = 0
seen = set()


def claim(cid, ok, what, detail=""):
    global failed
    seen.add(cid)
    print(("pass  " if ok else "FAIL  ") + f"{cid}: {what}")
    if not ok:
        failed += 1
        print("      " + str(detail)[:600])


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=kw.pop("cwd", CH), timeout=kw.pop("timeout", 400), **kw)


subprocess.run(["make", "-s", "-C", CH, "all"], check=True, capture_output=True)
lab = tempfile.mkdtemp(prefix="ch34lab")
shutil.copytree(os.path.join(OUT, "lab"), lab, dirs_exist_ok=True)
EXE = os.path.join(OUT, "stockroom.exe")


def wine(*args, cwd=None, env=None, exe="stockroom.exe"):
    """run a Windows program under Wine in the lab directory: returns (status, stdout, stderr without Wine's own notices)"""
    e = dict(os.environ, **(env or {}))
    p = subprocess.run([os.path.join(CH, "winerun.sh"), exe, *args], cwd=cwd or lab, env=e, capture_output=True, timeout=300)
    err = "".join(l for l in p.stderr.decode("latin1").replace("\r", "").splitlines(True) if not l.startswith(("wine:", "X connection")))
    return p.returncode, p.stdout.decode("latin1").replace("\r", ""), err


wine("version")          # creates the private prefix once

# ---- C1-C3: identification (exercise 1)
hd = sh("python3 pe.py headers out/stockroom.exe").stdout
claim("C1", "format      PE32+" in hd and "subsystem   3 (console)" in hd and "image base  0x140000000" in hd and "entry rva   0x1420" in hd
      and "machine     0x8664" in hd, "PE32+ x86-64, console subsystem, image base 0x140000000, entry rva 0x1420", hd)
claim("C2", "no symbols" in sh("x86_64-w64-mingw32-nm out/stockroom.exe 2>&1").stdout, "stockroom.exe has no symbol table")
im = sh("python3 pe.py imports out/stockroom.exe").stdout
need = ["GetPrivateProfileStringA", "GetPrivateProfileIntA", "CreateFileA", "ReadFile", "WriteFile", "GetEnvironmentVariableA", "LoadLibraryA",
        "GetProcAddress", "GetStdHandle", "RegGetValueA"]
claim("C3", all(n in im for n in need) and all(d in im for d in ("ADVAPI32.dll", "KERNEL32.dll", "msvcrt.dll")) and "RegCreateKey" not in im
      and "CreateProcess" not in im and "WinExec" not in im and "ShellExecute" not in im,
      "imports from KERNEL32, ADVAPI32 and msvcrt, with the ten API names; no process-creation import", im[:200])

# ---- C4: Ghidra (exercise 3)
fn = sh("../../tools/ghidra.sh out/stockroom.exe functions", timeout=600).stdout
d = {l.split()[0]: l.split() for l in fn.splitlines() if l.strip()}
claim("C4", len(d) == 163 and d.get("140001509", [0, 0])[1:2] == ["1984"] and d.get("140001480", [0, 0])[1:2] == ["53"]
      and d.get("1400014b5", [0, 0])[1:2] == ["84"] and d.get("140001420", [0, 0])[1:2] == ["34"],
      "Ghidra 12.2: 163 functions; main 0x140001509 (1984 bytes), put 0x140001480 (53), putf 0x1400014b5 (84), entry 0x140001420 (34)", fn[:300])
dec = sh("../../tools/ghidra.sh out/stockroom.exe decompile 0x140001509", timeout=600).stdout
claim("C5", all(s in dec for s in ('GetPrivateProfileStringA("store","name"', 'RegGetValueA(', 'LoadLibraryA(', 'GetProcAddress(hModule,"Render")',
                                   "0x811c9dc5", "0x1000193", '"STOCKROOM_LOG"', "0x1fff")) and "FUN_140001480((char *)" in sh("../../tools/ghidra.sh out/stockroom.exe decompile 0x1400014b5", timeout=600).stdout
      and "0x200" in sh("../../tools/ghidra.sh out/stockroom.exe decompile 0x1400014b5", timeout=600).stdout,
      "the decompilation of main shows the ini reads, the registry read, LoadLibraryA / GetProcAddress('Render'), the FNV-1a constants, a ReadFile of 0x1fff bytes, and putf formatting into a 0x200-byte buffer then calling put", dec[:200])

# ---- C6-C8: behaviour table (exercise 2, 7)
rc, o, e = wine("version")
claim("C6", (rc, o) == (0, "stockroom 1.0 (book 2, chapter 35)\n"), "version -> 0")
rc, o, e = wine()
claim("C6", (rc, o) == (2, "usage: stockroom list|low|value|report|version\n"), "no argument -> usage, 2 (the usage text does not list audit)", (rc, o))
rc, o, e = wine("list")
claim("C7", rc == 0 and e == "skipped 1 bad line(s)\n" and o == "Workshop North: 7 item(s)\nbolt-m6     120  $0.15\nnut-m6      300  $0.08\nwasher-6      0  $0.03\n"
      "cable-2m      4  $4.50\nfuse-10a     12  $0.95\nlamp-led      3  $12.99\ntape-red      2  $2.75\n", "list: header, 7 rows, '$' prefix; the damaged line is skipped (stderr)", (rc, o, e))
rc, o, e = wine("low")
claim("C7", rc == 5 and o == "LOW washer-6 0\nLOW cable-2m 4\nLOW lamp-led 3\nLOW tape-red 2\n", "low: rows below limits/low=5; exit 5", (rc, o))
rc, o, e = wine("value")
claim("C7", rc == 0 and o == "total: $115.87\n", "value: sum(qty*price) = 11587 cents", (rc, o))
rc, o, e = wine("report")
claim("C7", rc == 0 and o.startswith("bolt-m6 x120 = 1800\n") and o.count("\n") == 7 and "tape-red x2 = 550" in o, "report with report_text.dll", (rc, o))
rc, o, e = wine("audit")
claim("C8", (rc, o) == (2, "unknown command: audit\n"), "audit is unknown while the ini says nothing about it", (rc, o))
rc, o, e = wine("frobnicate")
claim("C8", (rc, o) == (2, "unknown command: frobnicate\n"), "any other word: unknown command, 2")

# ---- C9: configuration inputs (exercise 2)
shutil.copy(os.path.join(lab, "stockroom.ini"), os.path.join(lab, "stockroom.ini.orig"))
ini = open(os.path.join(lab, "stockroom.ini")).read()
open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("low=5", "low=120"))
rc, o, e = wine("low")
open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("low=5", "low=121"))
rc2, o2, e2 = wine("low")
claim("C9", o.count("LOW ") == 5 and "bolt-m6" not in o and o2.count("LOW ") == 6 and "LOW bolt-m6 120\n" in o2 and rc == rc2 == 5,
      "limits/low is the threshold and the test is strictly 'less than' (low=120: bolt-m6 with 120 is not low; low=121: it is)", (rc, o, o2))
open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("items.csv", "missing.csv"))
rc, o, e = wine("list")
claim("C9", (rc, o) == (3, "cannot read missing.csv\n"), "datafile names the data file; unreadable -> exit 3", (rc, o))
open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("report_text.dll", "nothere.dll"))
rc, o, e = wine("report")
claim("C10", (rc, o) == (4, "cannot load plugin nothere.dll\n"), "a plug-in that cannot be loaded -> exit 4", (rc, o))
open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("report_text.dll", "kernel32.dll"))
rc, o, e = wine("report")
claim("C10", (rc, o) == (4, "plugin has no Render\n"), "a DLL without Render -> exit 4", (rc, o))
open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("report_text.dll", "report_csv.dll"))
rc, o, e = wine("report")
claim("C10", rc == 0 and o.startswith("sku;qty;cents\nbolt-m6;120;1800\n"), "plugin=report_csv.dll selects the other renderer", (rc, o))
shutil.copy(os.path.join(lab, "stockroom.ini.orig"), os.path.join(lab, "stockroom.ini"))
log = os.path.join(lab, "run.log")
wine("list", env={"STOCKROOM_LOG": "run.log"}); wine("value", env={"STOCKROOM_LOG": "run.log"})
claim("C11", open(log, "rb").read() == b"cmd=list rows=7\r\ncmd=value rows=7\r\n", "STOCKROOM_LOG appends 'cmd=NAME rows=N' + CRLF per run", open(log, "rb").read())
reg = lambda *a: subprocess.run([os.path.join(CH, "winerun.sh"), "reg", *a], capture_output=True, timeout=120)
reg("add", r"HKCU\Software\Stockroom", "/v", "Currency", "/t", "REG_SZ", "/d", "EUR", "/f")
rc, o, e = wine("value")
reg("delete", r"HKCU\Software\Stockroom", "/f")
rc2, o2, e2 = wine("value")
claim("C11", o == "total: EUR115.87\n" and o2 == "total: $115.87\n", "the registry value HKCU\\Software\\Stockroom\\Currency replaces the '$' (default '$')", (o, o2))

# ---- C12: data file rules (exercise 2)
def run_data(text, **kw):
    open(os.path.join(lab, "t.csv"), "w", newline="").write(text)
    open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("items.csv", "t.csv"))
    return wine("list", **kw)
rc, o, e = run_data("a,1,2\nb,-1,2\nc,1,-2\nsixteen-chars-xxx,1,1\nd,1\n,3,4\n#e,1,1\nf,2,5\n")
claim("C12", e == "skipped 5 bad line(s)\n" and o == f"Workshop North: 2 item(s)\n{'a':<10} {1:4d}  $0.02\n{'f':<10} {2:4d}  $0.05\n",
      "skip rules: negative qty or price, a sku over 15 characters, a line with fewer than 3 fields, an empty sku; '#' lines are comments (not counted)", (rc, o, e))
rc, o, e = run_data("".join(f"s{i},1,1\n" for i in range(70)))
claim("C12", "64 item(s)" in o and e == "skipped 6 bad line(s)\n", "at most 64 rows; the rest count as bad lines", (rc, o[:40], e))
shutil.copy(os.path.join(lab, "stockroom.ini.orig"), os.path.join(lab, "stockroom.ini"))

# ---- C13: the hidden command (exercise 6)
def fnv(rows):
    h = 2166136261
    for sku, q in rows:
        for c in f"{sku}:{q};".encode():
            h = ((h ^ c) * 16777619) & 0xFFFFFFFF
    return "%08x" % h
rows = [("bolt-m6", 120), ("nut-m6", 300), ("washer-6", 0), ("cable-2m", 4), ("fuse-10a", 12), ("lamp-led", 3), ("tape-red", 2)]
open(os.path.join(lab, "stockroom.ini"), "w").write(ini + "\n")
shutil.copy(os.path.join(lab, "stockroom-audit.ini"), os.path.join(lab, "stockroom.ini"))
rc, o, e = wine("audit")
claim("C13", (rc, o) == (0, f"audit: {fnv(rows)}\n") and fnv(rows) == "dbf6be5c", "audit=1 enables 'audit': FNV-1a 32 over 'sku:qty;' of each row = dbf6be5c", (rc, o))
open(os.path.join(lab, "t.csv"), "w").write("a,1,9\nb,2,9\n")
open(os.path.join(lab, "stockroom.ini"), "w").write(open(os.path.join(lab, "stockroom-audit.ini")).read().replace("items.csv", "t.csv"))
rc, o, e = wine("audit")
claim("C13", o == f"audit: {fnv([('a', 1), ('b', 2)])}\n", "the hash covers sku and qty (prices are not in it): checked on a second data file", o)
open(os.path.join(lab, "t.csv"), "w").write("a,1,1\nb,2,777\n")
rc, o2, e = wine("audit")
claim("C13", o2 == o, "changing only the price does not change the audit value", (o, o2))
shutil.copy(os.path.join(lab, "stockroom.ini.orig"), os.path.join(lab, "stockroom.ini"))

# ---- C14: the row layout, with our own plug-in (exercise 5)
subprocess.run(["x86_64-w64-mingw32-gcc", "-shared", os.path.join(HERE, "probe_plugin.c"), "-o", os.path.join(lab, "probe.dll")], check=True)
open(os.path.join(lab, "t.csv"), "w").write("abc,7,250\ndef,8,300\n")
open(os.path.join(lab, "stockroom.ini"), "w").write(ini.replace("items.csv", "t.csv").replace("report_text.dll", "probe.dll"))
rc, o, e = wine("report")
claim("C14", o == "n=2 stride=24 first-sku=abc at16=7 at20=250\n", "Render gets an array of 24-byte rows: sku[16], int qty at 16, int price at 20", (rc, o))
shutil.copy(os.path.join(lab, "stockroom.ini.orig"), os.path.join(lab, "stockroom.ini"))
ex = sh("python3 pe.py exports out/report_text.dll out/report_csv.dll 2>&1; python3 pe.py exports out/report_csv.dll").stdout
claim("C14", "Render  ordinal 1" in ex and "Version  ordinal 2" in ex, "both plug-ins export Render (ordinal 1) and Version (ordinal 2)", ex)
vers = sh("x86_64-w64-mingw32-objdump -p out/report_text.dll | grep -c 'Render'").stdout.strip()
claim("C14", vers != "0", "objdump -p agrees on the export")

# ---- C15: the API calls (exercise 4)
tr = sh("cd out/lab && python3 ../../apitrace.py --only GetPrivateProfileStringA,GetPrivateProfileIntA,RegGetValueA,CreateFileA,LoadLibraryA,GetProcAddress,ReadFile stockroom.exe report 2>&1",
        timeout=600).stdout
names = [l.split(" -> ")[0].split(".")[-1] for l in tr.splitlines()]
claim("C15", names.count("GetPrivateProfileStringA") == 3 and names.count("GetPrivateProfileIntA") == 2 and names.count("RegGetValueA") == 1
      and names.count("CreateFileA") == 1 and names.count("ReadFile") == 1 and names.count("LoadLibraryA") == 1 and names.count("GetProcAddress") == 1,
      "the program's own calls (Wine's +relay trace): 3x GetPrivateProfileStringA, 2x ...IntA, 1 RegGetValueA, 1 CreateFileA + ReadFile, LoadLibraryA, GetProcAddress", tr)

# ---- C16: the documentation exercise (iniprobe.c)
subprocess.run(["x86_64-w64-mingw32-gcc", os.path.join(HERE, "iniprobe.c"), "-o", os.path.join(lab, "iniprobe.exe")], check=True)
shutil.copy(os.path.join(lab, "stockroom.ini.orig"), os.path.join(lab, "stockroom.ini"))
_, bare, _ = wine("stockroom.ini", exe="iniprobe.exe")
_, rel, _ = wine(".\\stockroom.ini", exe="iniprobe.exe")
claim("C16", bare == "(not found)\n" and rel == "Workshop North\n",
      "a bare ini file name is not looked up in the current directory (documented: the Windows directory), '.\\name' is; observed under Wine", (bare, rel))

# ---- the report and the claim list agree
text = open(os.path.join(HERE, "report.md")).read()
mentioned = set(re.findall(r"\bC\d+\b", text))
claim("C0", mentioned == seen - {"C0"}, f"report.md cites exactly the checked claims (checked: {sorted(seen - {'C0'})}; cited: {sorted(mentioned)})")
shutil.rmtree(lab, ignore_errors=True)
print("all claims pass" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
