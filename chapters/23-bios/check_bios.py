#!/usr/bin/env python3
"""check_bios.py - tests for Chapter 23: every image is a valid boot sector, and each program does what the chapter says when run
in QEMU (keys typed through the monitor, the text screen read back from video memory at B8000h)."""
import os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
from qemu_screen import Machine
fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra)); fails += not ok
subprocess.run(["make", "-s", "all"], check=True)

for img in ("hello_boot.bin", "boot_modifier.bin", "segments.bin", "stage1.bin"):
    d = open(img, "rb").read()
    check(len(d) == 512 and d[510:] == b"\x55\xaa", f"{img}: exactly 512 bytes, ending in the boot signature 55 AA")
check(len(open("disk.img", "rb").read()) == 1024, "disk.img: two sectors")
for obj in ("hello_boot", "boot_modifier", "segments", "stage1"):
    dis = subprocess.run(["objdump", "-d", "-M", "i8086,intel", obj + ".o"], capture_output=True, text=True).stdout
    check("calld" not in dis and "retd" not in dis, f"{obj}: every call and return is the 16-bit form (E8/C3, no 66 prefix)")

with Machine("hello_boot.bin") as m:
    check("Hello from a boot sector!" in m.screen(), "hello_boot prints its message", str(m.screen()))

MOD = {**{s: "-1" for s in range(3, 9)}, **{s: "0" for s in range(9, 13)}, **{s: "+1" for s in range(13, 19)}}
def session(scores):
    with Machine("boot_modifier.bin") as m:
        for s in scores:
            m.type(f"{s}\n")
        return m.screen()
# The screen holds 25 lines, so test the 16 valid scores in three sessions
valid = list(range(3, 19))
for chunk in (valid[:5], valid[5:10], valid[10:]):
    lines = session(chunk)
    text = "\n".join(lines)
    got = re.findall(r"Score \(3-18, q quits\): (\d+)\nModifier: ([-+0-9]+)", text)
    check(got == [(str(s), MOD[s]) for s in chunk], f"boot_modifier: scores {chunk[0]}-{chunk[-1]} give the modifiers of the rule", text)
text = "\n".join(session([2, 19, 0, 99, "", ]))
check(text.count("Score must be 3 to 18.") == 5, "boot_modifier: 2, 19, 0, 99 and an empty line are refused", text)
text = "\n".join(session(["1x7"]))
check("Score (3-18, q quits): 17\nModifier: +1" in text, "boot_modifier: a non-digit key (x) is ignored", text)
with Machine("boot_modifier.bin") as m:
    m.type("9\b3\n")
    check("Score (3-18, q quits): 3\nModifier: -1" in "\n".join(m.screen()), "boot_modifier: Backspace removes the last digit (9, Backspace, 3 is 3)", "\n".join(m.screen()))
    m.type("123\n")
    check("Score (3-18, q quits): 12\nModifier: 0" in "\n".join(m.screen()), "boot_modifier: a third digit is ignored (123 is read as 12)", "\n".join(m.screen()))
    m.type("q")
    check(m.screen()[-1].endswith("Bye."), "boot_modifier: q says goodbye and stops")

with Machine("segments.bin") as m:
    scr = m.screen()
    check("Written Z, read: Z" in scr[0], "segments: 0050:0000 and 0000:0500 are the same byte", scr[0])
    check(scr[1] == "B800h * 16 = 0x000B8000", "segments: B800h * 16 = B8000h", scr[1])
    check(scr[2].endswith("0x1234"), "segments: eax can be used in real mode", scr[2])
    check(scr[0][79] == "A", "segments: a character written to B800:009E appears at row 0, column 79", scr[0])
    cells = m.memory(0xB8000 + 158, 2)
    check(cells == b"A\x1f", "segments: the cell holds 'A' with attribute 1Fh", repr(cells))

with Machine("disk.img") as m:
    scr = m.screen()
    check(scr[-2:] == ["Stage 1: reading sector 2...", "Stage 2: running from sector 2, at address 7E00h."], "disk.img: stage 1 loads and runs stage 2", str(scr))
    check(m.memory(0x7E00, 5) == open("stage2.bin", "rb").read()[:5], "disk.img: sector 2 is in memory at 7E00h")
with Machine("stage1.bin") as m:
    check(m.screen()[-1] == "Disk read failed.", "stage1 alone (no second sector on the disk): the read fails and says so", str(m.screen()))

# Privileged instructions from a Linux program
for which, name in ((1, "hlt"), (2, "in al, 0x60"), (3, "int 0x10")):
    subprocess.run(["make", "-s", f"priv{which}"], check=True, capture_output=True)
    p = subprocess.run([f"./priv{which}"], capture_output=True)
    check(p.returncode == -11, f"a Linux program that executes `{name}` is killed by SIGSEGV", str(p.returncode))

# The C version of the hello boot sector
subprocess.run(["make", "-s", "-C", "c", "boot_c.bin"], check=True)
d = open("c/boot_c.bin", "rb").read()
check(len(d) == 512 and d[510:] == b"\x55\xaa", "c/boot_c.bin: 512 bytes, boot signature")
with Machine("c/boot_c.bin") as m:
    check("Hello from C in real mode!" in m.screen(), "the C boot sector prints its message", str(m.screen()))

# Facts about the machine that the chapter states (SeaBIOS under QEMU)
with Machine("hello_boot.bin") as m:
    ivt = m.memory(0, 0x400)
    import struct
    vec10 = struct.unpack("<HH", ivt[0x40:0x44])
    vec16 = struct.unpack("<HH", ivt[0x58:0x5c])
    check(vec10[1] != 0 and vec16[1] != 0, f"the interrupt vector table at 0000:0000 has entries for INT 10h ({vec10[1]:04X}:{vec10[0]:04X}) and INT 16h ({vec16[1]:04X}:{vec16[0]:04X})")
    check(m.memory(0x449, 1) == b"\x03", "the BIOS data area byte at 0040:0049 says video mode 3 (text, 80x25)")
    check(m.memory(0x7C00, 512)[:3] == open("hello_boot.bin", "rb").read()[:3] and m.memory(0x7DFE, 2) == b"\x55\xaa", "the boot sector sits at 0000:7C00 in memory, signature included")
    check(m.memory(0xB8000, 2)[:1] != b"", "video memory at B8000h can be read")

# The broken program of this chapter shows its symptom, and the solution fixes it.
for d, solved in (("broken", False), ("solutions", True)):
    base = os.path.join(HERE, "..", "..", "debugging", d, "23-clobbered-register")
    subprocess.run(["make", "-s", "-C", base], check=True)
    with Machine(os.path.join(base, "boot_modifier.bin")) as m:
        m.type("12\n"); m.type("2\n")
        txt = "\n".join(m.screen())
        if solved:
            check("Score (3-18, q quits): 12\nModifier: 0" in txt and "Score must be 3 to 18." in txt, "23-clobbered-register solution: 12 gives 0 and 2 is refused", txt)
        else:
            check("Score (3-18, q quits): 12\nModifier: -1" in txt and "Score (3-18, q quits): 2\nModifier: -1" in txt, "23-clobbered-register (broken): 12 gives -1 and 2 is accepted", txt)
    subprocess.run(["make", "-s", "-C", base, "clean"], check=True)
sys.exit(1 if fails else 0)
