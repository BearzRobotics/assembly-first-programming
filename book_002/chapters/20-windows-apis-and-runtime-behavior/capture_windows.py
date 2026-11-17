#!/usr/bin/env python3
"""capture_windows.py [OUTDIR] - run this chapter's programs, the registry tool and WinDbg's console engine (cdb) on a Windows guest, and write
the transcripts the chapter prints (default: transcripts/). Needs WINSSH, WINSCP and WINDEST (see ../18-.../winvm.py); `make windows` runs it.
The system-DLL stacks use Microsoft's public symbol server (the guest needs Internet access); their names and offsets belong to the guest's
build (10.0.22631.x): a different Windows update can change an offset. Everything on the guest stays in C:\\book2\\ch20."""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "18-building-a-windows-analysis-environment"))
import winvm  # noqa: E402

D = "C:\\book2\\ch20"
SYM = "srv*C:\\book2\\ch20\\sym*https://msdl.microsoft.com/download/symbols"


def capture(outdir):
    out = os.path.join(HERE, "out")
    winvm.put([os.path.join(out, f) for f in ("apisurvey.exe", "plug2.dll", "ntdirect.exe", "loaduser.exe", "unknown20.exe")], D)
    winvm.run(f"mkdir {D}\\decoy {D}\\solo 2>nul & echo.")
    winvm.put([os.path.join(out, "decoy", "plug2.dll")], D + "\\decoy")
    winvm.put([os.path.join(out, "solo", "apisurvey.exe")], D + "\\solo")
    res = {}
    res["windows-version.txt"] = re.search(r"10\.0\.\d+", winvm.run("ver")).group(0) + "\n"
    res["windows-run.txt"] = "".join(f"$ {c}\n" + winvm.status(D, c) for c in ("apisurvey.exe", "ntdirect.exe"))
    # DLL search: the same program, once with a decoy plug2.dll in the CURRENT directory, once with none anywhere near it
    a = winvm.run(f"cd /d {D}\\decoy && ..\\solo\\apisurvey.exe | findstr plug2")
    b = winvm.run(f"cd /d {D}\\solo && apisurvey.exe | findstr plug2")
    res["windows-search.txt"] = ("$ cd decoy   (a plug2.dll that triples is here; solo\\apisurvey.exe has no DLL beside it)\n$ ..\\solo\\apisurvey.exe\n"
                                 + a.strip() + "\n$ cd solo   (no plug2.dll anywhere on the search path)\n$ apisurvey.exe\n" + b.strip() + "\n")
    res["windows-layers.txt"] = winvm.cdb(
        D, "bp ntdll!NtCreateFile; g; k 4; bc *; bp ntdll!NtWriteFile; g; k 4; bc *; bp ntdll!NtCreateKey; g; k 5; bc *; "
           "bp ntdll!NtCreateUserProcess; g; k 5; q", "apisurvey.exe", symbols=SYM, timeout=900)
    raw = winvm.cdb(D, "u ntdll!NtClose L6; u ntdll!NtWriteFile L6; q", "loaduser.exe", raw=True)
    lines = []
    for l in raw.replace("\r", "").split("\n"):
        if l.startswith("ntdll!Nt"):
            lines.append(l)
        elif re.match(r"^[0-9a-f]{8}`[0-9a-f]{8} [0-9a-f]+\s+\w", l):
            l = re.sub(r"^[0-9a-f]{8}`[0-9a-f]{8} [0-9a-f]+\s+", "    ", l)
            if l.split()[:2] == ["int", "3"]:
                continue
            lines.append(re.sub(r"\s+\([0-9a-f]{8}`[0-9a-f]{8}\)$", "", l))
    res["windows-syscall.txt"] = "\n".join(lines) + "\n"
    mods = []
    for prog in ("loaduser.exe", "apisurvey.exe"):
        t = winvm.cdb(D, "bp ntdll!NtTerminateProcess; g; lm1m; q", prog)
        names = sorted(l.strip() for l in t.split("\n")[1:] if l.strip() and not l.startswith(("Breakpoint", "child:")))
        mods.append(f"$ cdb {prog}   (modules loaded when the process starts to exit)\n" + "\n".join(names))
    res["windows-modules.txt"] = "\n".join(mods) + "\n"
    regs = ""
    for c in ("reg add HKCU\\Software\\BookTwo\\Demo /v Answer /t REG_DWORD /d 42 /f", "reg query HKCU\\Software\\BookTwo\\Demo",
              "reg delete HKCU\\Software\\BookTwo /f", "reg query HKCU\\Software\\BookTwo"):
        regs += f"$ {c}\n" + re.sub(r"\n\n+", "\n", winvm.status(D, c))
    res["windows-reg.txt"] = regs
    res = {k: v.rstrip("\n") + "\n" for k, v in res.items()}
    for name, text in res.items():
        with open(os.path.join(outdir, name), "w") as f:
            f.write(text.rstrip("\n") + "\n")
    return res


if __name__ == "__main__":
    if not winvm.available():
        sys.exit("capture_windows.py: set WINSSH, WINSCP and WINDEST (see winvm.py)")
    od = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "transcripts")
    os.makedirs(od, exist_ok=True)
    capture(od)
    print("wrote", od)
