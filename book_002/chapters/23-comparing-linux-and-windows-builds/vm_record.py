#!/usr/bin/env python3
"""vm_record.py - re-record the Windows transcripts of Chapter 23 (windows/*.txt) on a real Windows machine.
Environment (so that no address or password is ever written in the repository):  WINSSH=ssh-wrapper  WINSCP=scp-wrapper  WINHOST=user@address
Copies the Windows builds, the inputs and abi.c to C:\\book2\\ch22, runs vm/run22.cmd there (it also compiles abi.c with the LLVM that is
installed on that machine) and splits the output into windows/NAME.txt.  Without the variables nothing happens and `make test` checks
the recorded files.   usage: vm_record.py [OUTDIR]"""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SSH, SCP, HOST = os.environ.get("WINSSH"), os.environ.get("WINSCP"), os.environ.get("WINHOST")
if not (SSH and SCP and HOST):
    print("vm_record.py: WINSSH, WINSCP and WINHOST are not set: nothing recorded")
    sys.exit(0)
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "windows")
os.makedirs(OUT, exist_ok=True)


def sh(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=300)


tmp = tempfile.mkdtemp()
for name, data in (("in1.bin", b"ab\r\ncd\x1a\nef\n"), ("in2.bin", b"ab\r\ncd\ne\n"), ("in3.bin", b"plain\n")):
    open(os.path.join(tmp, name), "wb").write(data)
files = [os.path.join(HERE, "out", "windows", f) for f in ("wcount-clang.exe", "wcount-gcc.exe", "tally.exe")]
files += [os.path.join(HERE, "samples", f) for f in ("sample.txt", "abi.c")] + [os.path.join(tmp, f) for f in ("in1.bin", "in2.bin", "in3.bin")]
files += [os.path.join(HERE, "vm", "run22.cmd"), os.path.join(HERE, "vm", "probe.ps1")]
r = sh(SCP, *files, f"{HOST}:C:/book2/ch22/")
if r.returncode:
    sys.exit("scp failed: " + r.stderr)
r = sh(SSH, r"C:\book2\ch22\run22.cmd")
text = r.stdout.replace("\r", "")
parts = re.split(r"^### (.*)$", text, flags=re.M)
for name, body in zip(parts[1::2], parts[2::2]):
    body = body.strip("\n")
    if name == "abi":                      # keep each function's instructions, without offsets, headers or padding
        out, cur = [], None
        for line in body.split("\n"):
            if line.startswith("clang version"):
                out.append(re.sub(r" \(https.*", "", line))
            elif line.startswith("@@ "):
                cur = line[3:]
                out.append(f"== {cur}")
            elif re.match(r"^\s*[0-9a-f]+:\s", line):
                ins = re.sub(r"^\s*[0-9a-f]+:\s*", "", line)
                if not ins.startswith("nop"):
                    out.append(ins)
        body = "\n".join(out)
    open(os.path.join(OUT, name.split()[0] + ".txt"), "w").write(body + "\n")
    print("recorded", name)
