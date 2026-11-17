# trace_options.py - Python in GDB: log every call of curl's per-option function (file address 0x19410) without ever stopping.
# getparameter(flag, nextarg, ...): the option as typed in rdi, the argument that follows it in rsi (0 if there is none).
import gdb
import os
import re


def load_base():
    out = gdb.execute("info proc mappings", to_string=True)
    exe = os.path.realpath(gdb.selected_inferior().progspace.filename)
    starts = [int(m.group(1), 16) for m in re.finditer(r"^\s*(0x[0-9a-f]+)\s+0x[0-9a-f]+\s+0x[0-9a-f]+\s+0x[0-9a-f]+\s+\S+\s+(\S+)\s*$", out, re.M)
              if os.path.realpath(m.group(2)) == exe]
    return min(starts)


def cstr(addr):
    return "(none)" if addr == 0 else gdb.selected_inferior().read_memory(addr, 64).tobytes().split(b"\0")[0].decode()


class OptionBreakpoint(gdb.Breakpoint):
    def stop(self):                       # called at every hit; returning False means "do not stop, carry on"
        flag, nxt = int(gdb.parse_and_eval("$rdi")), int(gdb.parse_and_eval("$rsi"))
        print(f"getparameter: flag={cstr(flag)} next={cstr(nxt)}")
        return False


gdb.execute("starti")
OptionBreakpoint(f"*{load_base() + 0x19410:#x}")
gdb.execute("continue")
