#!/usr/bin/env python3
"""winvm.py - optional helper: run commands on a real Windows machine reachable over ssh, and capture transcripts for Chapters 18-20.

The book's tests must pass on a machine WITHOUT Windows, so nothing here is required: every chapter's transcripts are stored in
its transcripts/ directory and pinned by the prose test. When the environment variables WINSSH and WINSCP name two executables
(your own wrappers around `ssh` and `scp` for the guest), `make windows` re-captures the transcripts and the exercise checkers compare
the fresh capture with the stored one. Nothing about the guest (address, user, password) is stored in the repository.

  WINSSH  program that runs one cmd.exe command line on the guest:   $WINSSH 'dir C:\\book2'
  WINSCP  program with scp's arguments:                               $WINSCP file user@guest:C:/book2/ch19/
  WINDEST the guest's scp target prefix, e.g. user@192.0.2.10   (used as  $WINDEST:C:/book2/chNN/ )

Everything the captures create lives in C:\\book2\\chNN on the guest."""
import os
import re
import subprocess

WINSSH = os.environ.get("WINSSH")
WINSCP = os.environ.get("WINSCP")
WINDEST = os.environ.get("WINDEST")


def available():
    return bool(WINSSH and WINSCP and WINDEST and os.access(WINSSH, os.X_OK) and os.access(WINSCP, os.X_OK))


def run(cmd, timeout=300):
    p = subprocess.run([WINSSH, cmd], capture_output=True, text=True, timeout=timeout)
    return (p.stdout + p.stderr).replace("\r", "")


def put(files, rdir):
    run(f"mkdir {rdir} 2>nul & echo.")
    subprocess.run([WINSCP] + list(files) + [f"{WINDEST}:{rdir.replace(chr(92), '/')}/"], check=True, timeout=300)


CDB_FIND = ('powershell -NoProfile -Command "(Get-ChildItem \'C:\\Program Files\\WindowsApps\\Microsoft.WinDbg_*\\amd64\\cdb.exe\' '
            '| Select -First 1).FullName"')
_cdb = None


def cdb_path():
    global _cdb
    if _cdb is None:
        _cdb = run(CDB_FIND).strip().splitlines()[-1]
    return _cdb


def cdb(rdir, commands, target, symbols=None, timeout=300, raw=False):
    """Run cdb in directory RDIR on TARGET with a ;-separated command string; returns the normalised transcript."""
    y = f' -y "{symbols}"' if symbols else ""
    out = run(f'cd /d {rdir} && "{cdb_path()}" -c "{commands}"{y} {target}', timeout)
    return out if raw else normalise(out)




def normalise(text):
    """Keep what the book pins: drop the debugger's banner and extension-gallery chatter, and mask what changes from run to run
    (process and thread ids, load addresses, the checksum warning, the symbol cache directory's GUID)."""
    keep, skip = [], True
    for line in text.split("\n"):
        if skip:
            if line.startswith(("ModLoad:", "(")) or "cdb: Reading initial command" in line:
                skip = False
            else:
                continue
        keep.append(line)
    out = "\n".join(keep)
    out = re.sub(r"^\([0-9a-f]+\.[0-9a-f]+\)", "(PID.TID)", out, flags=re.M)
    out = re.sub(r"^ModLoad: .*\n", "", out, flags=re.M)
    out = re.sub(r"^\(PID\.TID\): Break instruction exception - code 80000003 \(first chance\)\nntdll!\w+\+0x[0-9a-f]+:\n.*\n", "", out, flags=re.M)
    out = re.sub(r"^0:000> cdb: Reading initial command '(.*)'$", r"cdb -c '\1'", out, flags=re.M)
    out = re.sub(r"Timestamp:(\s+)[0-9A-F]{8} \(This is a reproducible", r"Timestamp:\1<hash> (This is a reproducible", out)
    out = re.sub(r"^NatVis script unloaded.*\n", "", out, flags=re.M)
    out = re.sub(r"^quit:\n?", "", out, flags=re.M)
    out = re.sub(r"\*\*\* WARNING: Unable to verify checksum.*\n", "", out)
    out = re.sub(r"(\\sym\\[^\\]+\\)[0-9A-F]{33}(\\)", r"\1<GUID+age>\2", out)
    # an address whose high 32 bits are not 0 or 1 (a heap, stack or ASLR-placed image address) changes from run to run
    out = re.sub(r"\b(?!0000000[01]`)[0-9a-f]{8}`[0-9a-f]{8}\b", "<addr>", out)
    out = re.sub(r"\b(?!0000000[01])[0-9a-f]{16}\b", "<addr>", out)
    out = re.sub(r"[ \t]+\n", "\n", out)
    return out.strip("\n") + "\n"


def status(rdir, exe_and_args, timeout=300):
    """Run a program on the guest and return its output followed by a line 'status N' (cmd.exe's errorlevel)."""
    out = run(f'cd /d {rdir} && cmd /v:on /c "{exe_and_args} & echo status !errorlevel!"', timeout)
    return out.strip("\n") + "\n"
