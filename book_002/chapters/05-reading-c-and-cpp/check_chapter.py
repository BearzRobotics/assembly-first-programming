#!/usr/bin/env python3
"""check_chapter.py - the tests of Chapter 5 itself (run `make` first): the programs, and the claims the text makes about their machine code."""
import os
import re
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.stdout + r.stderr


want = ["widths   -91", "shifts   -116", "logic    1 -1 0", "element  12", "field    202", "count    5", "total    18", "pick     50 -1", "apply    121"]
for b in ("out/cdemo_o0", "out/cdemo_o1"):
    check(run(b).splitlines() == want, f"{b} prints the nine expected lines")
check(run("out/shapes").strip() == "total 24.0", "shapes prints total 24.0 (3*2*2 + 3*4)")

# 5.2: widths -> signed and unsigned loads
d = run("./show.sh", "out/cdemo_o0", "widths")
check("movsx  edx,BYTE PTR [rbp-0x4]" in d and "movzx  eax,BYTE PTR [rbp-0x8]" in d and "movsx  eax,WORD PTR [rbp-0xc]" in d and "shr    eax,1" in d,
      "5.2: widths: movsx byte, movzx byte, movsx word, shr for the unsigned shift")
# 5.3: shifts -> sar for signed, shr for unsigned
d = run("./show.sh", "out/cdemo_o0", "shifts")
check("sar" in d and "shr" in d, "5.3: shifts uses sar and shr")
# 5.4: element scales by 4
d = run("./show.sh", "out/cdemo_o0", "element")
check("lea    rdx,[rax*4+0x0]" in d and "cdqe" in d and "add    rax,0x4" in d, "5.4: element: cdqe, scale 4, add 4")
# 5.6: the structure offsets
d = run("./show.sh", "out/cdemo_o0", "field")
check("[rax+0x4]" in d and "WORD PTR [rax+0x8]" in d and "BYTE PTR [rax+0xd]" in d, "5.6: field reads offsets 4 (dword), 8 (word), 0xd (byte)")
sz = run("python3", "-c", "import ctypes\nclass R(ctypes.Structure):\n _fields_=[('id',ctypes.c_uint32),('balance',ctypes.c_int32),('flags',ctypes.c_uint16),('name',ctypes.c_char*12)]\n"
         "print(ctypes.sizeof(R), R.balance.offset, R.flags.offset, R.name.offset)").split()
check(sz == ["24", "4", "8", "10"], "5.6: rec_t is 24 bytes: balance at 4, flags at 8, name at 10 (so name[3] is at 13)")
# 5.7: the jump table of pick at -O1
elf = open("out/cdemo_o1", "rb").read()
sec = run("readelf", "-S", "-W", "out/cdemo_o1")
m = re.search(r"\.rodata\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)", sec)
va, off = int(m.group(1), 16), int(m.group(2), 16)
tab = struct.unpack("<5Q", elf[off + 0x402008 - va: off + 0x402008 - va + 40])
check([hex(t) for t in tab] == ["0x401203", "0x401221", "0x401209", "0x40120f", "0x401215"], "5.7: the jump table of pick at 0x402008 has five entries")
d = run("./show.sh", "out/cdemo_o1", "pick")
check("jmp    QWORD PTR [rdi*8+0x402008]" in d and "cmp    edi,0x4" in d, "5.7: pick at -O1 is cmp 4, ja, jmp through the table")
# 5.11: the vtable of Circle
nm = run("nm", "out/shapes")
vt = int(re.search(r"([0-9a-f]+) V _ZTV6Circle", nm).group(1), 16)
area = int(re.search(r"([0-9a-f]+) W _ZNK6Circle4areaEv", nm).group(1), 16)
elf = open("out/shapes", "rb").read()
sec = run("readelf", "-S", "-W", "out/shapes")
m = re.search(r"\.rodata\s+PROGBITS\s+([0-9a-f]+)\s+([0-9a-f]+)", sec)
va, off = int(m.group(1), 16), int(m.group(2), 16)
slots = struct.unpack("<5Q", elf[off + vt - va: off + vt - va + 40])
check(vt == 0x402058 and slots[0] == 0 and slots[1] == 0 and slots[2] != 0 and slots[4] == area == 0x4013ca,
      "5.11: _ZTV6Circle: two header words, two destructors, then area at +0x20 (the object's vptr points at +0x10)")
d = run("./show.sh", "out/shapes", "_Z10total_areaPP5Shapei")
check("add    rax,0x10" in d and "call   rdx" in d, "5.11: total_area loads a vtable slot at +0x10 and calls through rdx")
check("c++filt" and run("c++filt", "_ZNK6Circle4areaEv").strip() == "Circle::area() const", "5.11: c++filt demangles _ZNK6Circle4areaEv")
# the Ghidra statements of the text
g = run("../../tools/ghidra.sh", "out/cdemo_o0", "decompile", "field")
check("*(ushort *)(param_1 + 8)" in g and "*(int *)(param_1 + 4)" in g and "(param_1 + 0xd)" in g, "5.6: Ghidra shows the three field accesses as offsets 4, 8, 0xd")
g = run("../../tools/ghidra.sh", "out/shapes", "decompile", "total_area")
check("(**(code **)(*(long *)param_1[local_14] + 0x10))" in g, "5.11: Ghidra shows the virtual call as (**(code **)(*(long *)p + 0x10))(p)")
sys.exit(1 if bad else 0)
