#!/usr/bin/env python3
"""calltrace.py - watch a value move between functions: the arguments each helper of recfilter receives (read from the
registers the System V convention uses), and what it returns, for the FIRST record of the input.

    python3 calltrace.py PROGRAM INPUT

The program may be stripped: the five addresses below are the ones Chapter 4's techniques find (the call targets of
handle_line, in call order). Only the first call of each function is shown."""
import os, subprocess, sys, tempfile

prog, infile = sys.argv[1], os.path.abspath(sys.argv[2])
# name, entry address, what to print at entry, what to print after the call returns
CALLS = [
    ("copy_name", 0x40121b, "a source string  rsi = '%s'   limit n = edx = %d", "(char*)$rsi, (int)$edx",
     "the destination now holds '%s'", "(char*)$dst"),
    ("parse_qty", 0x401180, "the text  rdi = '%s'   out pointer rsi", "(char*)$rdi",
     "eax = %d,  *rsi = %d", "(int)$eax, *(int*)$out"),
    ("parse_code", 0x4011ce, "the text  rdi = '%s'   out pointer rsi", "(char*)$rdi",
     "eax = %d,  *rsi = %#x", "(int)$eax, *(unsigned*)$out"),
    ("checksum", 0x40127a, "the record  rdi: name = '%s', qty = %d, code = %#x", "(char*)$rdi, *(int*)($rdi+16), *(unsigned*)($rdi+20)",
     "eax = %#010x", "(unsigned)$eax"),
]
py = ["import gdb", "seen = set()"]
for name, addr, fmt_in, args_in, fmt_out, args_out in CALLS:
    cmd_in = 'printf "%s\\n", %s' % (f"{name:<10} called:   {fmt_in}", args_in)
    cmd_out = 'printf "%s\\n", %s' % (f"{name:<10} returned: {fmt_out}", args_out)
    py.append(f"""
class Bp_{name}(gdb.Breakpoint):
    def stop(self):
        if "{name}" in seen:
            return False
        seen.add("{name}")
        gdb.execute("set $dst = $rdi")
        gdb.execute("set $out = $rsi")
        gdb.execute({cmd_in!r})
        ret = int(gdb.parse_and_eval("*(long*)$rsp"))
        Ret_{name}(ret)
        return False

class Ret_{name}(gdb.Breakpoint):
    def __init__(self, addr):
        super().__init__("*%#x" % addr, internal=True, temporary=True)
    def stop(self):
        gdb.execute({cmd_out!r})
        self.enabled = False
        return False

Bp_{name}("*{addr:#x}")""")
py.append('gdb.execute("run < %s > /dev/null")' % infile)
with tempfile.NamedTemporaryFile("w", suffix=".py", delete=False) as f:
    f.write("\n".join(py))
    pyfile = f.name
out = subprocess.run(["gdb", "-batch", "-ex", "set debuginfod enabled off", "-ex", "set startup-with-shell on",
                      "-ex", "set pagination off", "-x", pyfile, prog], capture_output=True, text=True, timeout=300).stdout
os.unlink(pyfile)
for line in out.splitlines():
    if line.startswith(tuple(c[0] for c in CALLS)):
        print(line)
