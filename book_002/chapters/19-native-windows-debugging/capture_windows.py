#!/usr/bin/env python3
"""capture_windows.py [OUTDIR] - run this chapter's programs under the real Windows debugger (cdb, the console engine of WinDbg) on a Windows
guest, and write the transcripts the chapter prints (default: transcripts/). Needs WINSSH, WINSCP and WINDEST (see
../18-building-a-windows-analysis-environment/winvm.py); `make windows` runs it. Everything on the guest stays in C:\\book2\\ch19."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "18-building-a-windows-analysis-environment"))
import winvm  # noqa: E402

D = "C:\\book2\\ch19"
SESSIONS = {
    "windows-triple.txt": ("bp dbgdemo!triple; g; r rcx; dq @rsp L1; k 2; gu; r rax; q", "dbgdemo.exe"),
    "windows-fault.txt": ("g; .exr -1; r rip; k 2; g; q", "faults.exe av"),
    "windows-seh.txt": ("g; .exr -1; g; q", "sehdemo.exe"),
    "windows-dll.txt": ("sxe ld:plug; g; lm m plug; bu plug!plug_scale; g; k 1; q", "host.exe"),
}


def capture(outdir):
    out = os.path.join(HERE, "out")
    winvm.put([os.path.join(out, f) for f in ("dbgdemo.exe", "faults.exe", "host.exe", "plug.dll", "sehdemo.exe", "crashme.exe")], D)
    res = {}
    for name, (cmds, target) in SESSIONS.items():
        res[name] = winvm.cdb(D, cmds, target)
    res["windows-writefile.txt"] = (winvm.cdb(D, "bp KERNELBASE!WriteFile; g; r r8; da @rdx; dq @rsp+28 L1; k 2; q", "dbgdemo.exe") + "---\n"
                                    + winvm.cdb(D, "bp KERNEL32!WriteFile; g; ln @rip; k 1; q", "dbgdemo.exe"))
    ver = winvm.run("ver").strip().splitlines()[-1]
    res["windows-run.txt"] = "".join(f"$ {c}\n" + winvm.status(D, c) for c in ("faults.exe av", "faults.exe div0", "host.exe"))
    import re
    res["windows-version.txt"] = re.search(r"10\.0\.\d+", ver).group(0) + "\n"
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
