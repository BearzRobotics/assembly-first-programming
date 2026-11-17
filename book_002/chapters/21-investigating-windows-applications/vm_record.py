#!/usr/bin/env python3
"""vm_record.py - re-record the Windows transcripts of Chapter 21 (windows/*.txt) on a real Windows machine.
Needs a Windows 11 machine reachable by ssh and scp; the commands are given in the environment, so that no address or password
is ever written in the repository:   WINSSH=/path/to/ssh-wrapper  WINSCP=/path/to/scp-wrapper  WINHOST=user@address
The program files are copied to C:\\book2\\ch21 on that machine; the Microsoft DLLs that section 21.10 inspects are copied *from* it
into a temporary directory (they are not kept in the repository) and read with pe.py and llvm-objdump here.
Without these variables the script does nothing and `make test` uses the transcripts that are already recorded.
usage: vm_record.py [OUTDIR]      (default: windows/)"""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SSH, SCP, HOST = os.environ.get("WINSSH"), os.environ.get("WINSCP"), os.environ.get("WINHOST")
if not (SSH and SCP and HOST):
    print("vm_record.py: WINSSH, WINSCP and WINHOST are not set: nothing recorded")
    sys.exit(0)
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "windows")
os.makedirs(OUT, exist_ok=True)
REMOTE = "C:/book2/ch21"


def sh(*cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=300, **kw)


files = [os.path.join(HERE, "out", f) for f in ("greeter.exe", "clicker.exe", "host.exe", "plugin.dll", "helper.dll", "badge.exe")]
files.append(os.path.join(HERE, "vm", "run21.cmd"))
r = sh(SCP, *files, f"{HOST}:{REMOTE}/")
if r.returncode:
    sys.exit("scp failed: " + r.stderr)
r = sh(SSH, r"C:\book2\ch21\run21.cmd")
text = r.stdout.replace("\r", "")
sections = re.split(r"^### (.*)$", text, flags=re.M)
for name, body in zip(sections[1::2], sections[2::2]):
    body = body.strip("\n")
    if name == "modload":                       # keep the module names, in load order; addresses are different at every run
        body = "\n".join(re.sub(r"^ModLoad: \S+ \S+\s+", "", l).replace("\\", "/").split("/")[-1] for l in body.split("\n"))
    open(os.path.join(OUT, name.split()[0] + ".txt"), "w").write(body + "\n")
    print("recorded", name)

# the Microsoft DLLs of section 21.10: copied out of the machine, read here
tmp = tempfile.mkdtemp()
for d in ("kernel32", "kernelbase", "ntdll"):
    r = sh(SCP, f"{HOST}:C:/Windows/System32/{d}.dll", tmp + "/")
    if r.returncode:
        sys.exit("scp of " + d + " failed: " + r.stderr)
pe = os.path.join(HERE, "pe.py")
lines = []
for dll, names in (("kernel32", "WriteFile|HeapAlloc|CreateFileA|ExitProcess"), ("kernelbase", "WriteFile|HeapAlloc|CreateFileA|ExitProcess")):
    out = sh(sys.executable, "-I", pe, "exports", f"{tmp}/{dll}.dll").stdout
    lines += [f"{dll}.dll"] + [l for l in out.split("\n") if re.search(rf"^\s+({names})\s", l)]
open(os.path.join(OUT, "exports.txt"), "w").write("\n".join(lines) + "\n")
print("recorded exports")


def stub(dll, name, count):
    """the first COUNT instructions of an exported function: found through the export table, disassembled with llvm-objdump"""
    sys.path.insert(0, HERE)
    import pe as peread
    p = peread.PE(f"{tmp}/{dll}.dll")
    rva = [r for n, o, r, f in p.exports()[1] if n == name][0]
    out = sh("llvm-objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={p.base + rva:#x}",
             f"--stop-address={p.base + rva + 64:#x}", f"{tmp}/{dll}.dll").stdout
    ins = [re.sub(r"^\s*[0-9a-f]+:\s*", "", l) for l in out.split("\n") if re.match(r"^\s*[0-9a-f]+:", l)]
    ins = [re.sub(r"0x[0-9a-f]+ <", "<", re.sub(r"# 0x[0-9a-f]+", "#", i)) for i in ins]
    return ins[:count]


open(os.path.join(OUT, "kernel32-writefile.txt"), "w").write("\n".join(stub("kernel32", "WriteFile", 1)) + "\n")
lines = []
for name in ("NtWriteFile", "NtCreateFile", "NtClose"):
    lines += [name + ":"] + ["    " + i for i in stub("ntdll", name, 8)]
open(os.path.join(OUT, "ntdll-stubs.txt"), "w").write("\n".join(lines) + "\n")
print("recorded stubs")
