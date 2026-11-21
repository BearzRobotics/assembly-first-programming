#!/usr/bin/env python3
"""capture_windows.py [OUTDIR] - run this chapter's programs and the real Windows debugger (cdb, the console engine of WinDbg) on a Windows
guest, and write the transcripts the chapter prints (default: transcripts/). Needs WINSSH, WINSCP and WINDEST (see winvm.py);
`make windows` runs it. Everything on the guest stays in C:\\book2\\ch18."""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import winvm  # noqa: E402

D = "C:\\book2\\ch18"


def capture(outdir):
    out = os.path.join(HERE, "out")
    winvm.put([os.path.join(out, f) for f in ("symdemo.exe", "symdemo.pdb", "symdemo-nodebug.exe", "hello_mingw.exe")], D)
    winvm.run(f"mkdir {D}\\nopdb 2>nul & copy /y {D}\\symdemo.exe {D}\\nopdb\\ >nul & echo.")
    res = {}
    ver = winvm.run("ver")
    res["windows-version.txt"] = re.search(r"10\.0\.\d+", ver).group(0) + "\n"
    res["windows-run.txt"] = "".join(f"$ {c}\n" + winvm.status(D, c) for c in ("symdemo.exe", "hello_mingw.exe"))
    # the PDB beside the program: cdb finds it by GUID and age and copies it into its symbol cache
    raw = winvm.cdb(D, "x symdemo!*; lmvm symdemo; q", "symdemo.exe", raw=True)
    s1 = winvm.normalise(raw)
    res["windows-symbols.txt"] = "\n".join(l for l in s1.split("\n") if not l.startswith("    ") or "Loaded symbol" in l or "Image was built" in l or "Timestamp" in l) + "\n"
    key = re.search(r"\\sym\\(symdemo\.pdb)\\([0-9A-F]{33})\\symdemo\.pdb", raw)
    sys.path.insert(0, HERE)
    from pe_info import PE
    mine = PE(os.path.join(out, "symdemo.exe")).symbol_server_key()
    theirs = f"{key.group(1)}/{key.group(2)}/symdemo.pdb" if key else "(not found)"
    res["windows-symkey.txt"] = f"key computed by pe_info.py     {re.sub('[0-9A-F]{33}', '<GUID+age>', mine)}\nkey in cdb's symbol cache       {re.sub('[0-9A-F]{33}', '<GUID+age>', theirs)}\nthe two keys are identical: {'yes' if mine == theirs else 'NO'}\n"
    # the same image with no PDB on the symbol path
    s2 = winvm.cdb(D + "\\nopdb", "x symdemo!*; lmvm symdemo; q", "symdemo.exe", symbols=D + "\\nopdb")
    res["windows-nopdb.txt"] = "\n".join(l for l in s2.split("\n") if not l.startswith("    ") or "Loaded symbol" in l) + "\n"
    # where the debugger looked (!sym noisy)
    n = winvm.cdb(D, "!sym noisy; .reload /f symdemo.exe; q", "symdemo.exe", symbols=D + "\\nopdb")
    keep = [l for l in n.split("\n") if "symdemo" in l.lower() and "MarkOperation" not in l]
    res["windows-noisy.txt"] = "\n".join(l.replace("c:\\book2\\ch18", "<dir>").replace("C:\\book2\\ch18", "<dir>") for l in keep) + "\n"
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
