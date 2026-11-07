#!/usr/bin/env python3
"""check_ch22.py - build and run the Chapter 22 exercise solutions in QEMU and compare with the verified results."""
import os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.abspath(os.path.join(HERE, "..", "..", "..", "chapters", "22-bios"))
sys.path.insert(0, CH)
from qemu_screen import Machine
tmp = tempfile.mkdtemp(); fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra)); fails += not ok
def build(name, text=0x7C00):
    obj = f"{tmp}/{name}.o"; out = f"{tmp}/{name}.bin"
    subprocess.run(["llvm-mc", "-filetype=obj", "-triple=i386-unknown-none", "-I", CH, "-o", obj, f"{HERE}/{name}.asm"], check=True)
    subprocess.run(["ld", "-m", "elf_i386", f"-Ttext={text:#x}", "--oformat=binary", "-o", out, obj], check=True)
    return out

img = build("ex1-color")
with Machine(img) as m:
    cells = m.memory(0xB8000 + 12 * 160, 10)
    check(cells == b"Y\x1ee\x1el\x1el\x1eo\x1e", "ex1: the cells of row 12 hold the text with attribute 1Eh (yellow on blue)", repr(cells))

img = build("ex3-roll")
check(os.path.getsize(img) == 512, "ex3: still one sector")
with Machine(img) as m:
    for _ in range(8):
        m.type("r")
    m.type("12\n")
    txt = "\n".join(m.screen())
    rolls = [int(x) for x in re.findall(r"Rolled 3d6: (\d+)", txt)]
    check(len(rolls) >= 5 and all(3 <= r <= 18 for r in rolls) and len(set(rolls)) > 1, "ex3: `r` prints rolls of 3d6 (3-18) that are not all equal", txt)
    check("Modifier: 0" in txt, "ex3: scores still work after rolls", txt)

img = build("ex4-aliases")
with Machine(img) as m:
    check(m.screen()[-1].endswith("QQQQ."), "ex4: four of the five names are the same byte as 0000:0500 (all but 0100:F500)", str(m.screen()))

img = build("ex5-hex32")
with Machine(img) as m:
    check(m.screen()[-1] == "0xDEADBEEF", "ex5: 0xDEADBEEF printed as two 16-bit halves", str(m.screen()))
dis = subprocess.run(["objdump", "-d", "-M", "i8086,intel", f"{tmp}/ex5-hex32.o"], capture_output=True, text=True).stdout
check("66 b8 ef be ad de" in dis, "ex5: the 32-bit constant is mov eax with the 66 prefix (66 b8 ef be ad de)", dis[:400])

s1 = build("ex6-stage1")
s2 = build("ex6-stage2", 0x7E00)
disk = f"{tmp}/disk3.img"
open(disk, "wb").write(open(s1, "rb").read() + open(s2, "rb").read())
check(os.path.getsize(disk) == 512 + 1024, "ex6: the disk image is three sectors")
with Machine(disk) as m:
    scr = m.screen()
    check(scr[-3:-1] == ["Stage 1: reading sector 2...", "Sector 2 at 7E00h."] and scr[-1] == "Sector 3 at 8000h.", "ex6: both sectors are loaded and run (7E00h, then 8000h)", str(scr))

img = build("challenge-compare")
with Machine(img) as m:
    for t in ("12\n", "15\n", "2\n", "9\n", "9\n", "3\n", "18\n", "18\n", "3\n"):
        m.type(t)
    txt = "\n".join(m.screen())
    for want in ("First 12 (mod 0), second 15 (mod +1): the second is higher.", "First 9 (mod 0), second 9 (mod 0): equal.",
                 "First 3 (mod -1), second 18 (mod +1): the second is higher.", "First 18 (mod +1), second 3 (mod -1): the first is higher."):
        check(want in txt or want in "\n".join(m.screen()), f"challenge: {want}", txt)
sys.exit(1 if fails else 0)
