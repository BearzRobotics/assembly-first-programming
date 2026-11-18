#!/usr/bin/env python3
"""check_ch29.py - build and check the Chapter 29 exercise solutions (run from anywhere; needs the chapter's sim/simrun built:
make -C ../../../chapters/29-arduino).
  ex1-blink-timer   the LED toggles every 500 ms from a Timer 1 interrupt
  ex2-echo          every byte received is sent back (simavr, and QEMU's serial port)
  ex3               the pins moved with --defsym LED=0 --defsym BUTTON=3
  ex4-cycles        a delay loop takes exactly 5014 cycles, as computed by hand
  ex5-squares       a table in flash, printed with lpm
  challenge-morse   SOS on the LED, against a model of the edge times
  doc-prescale      the Timer 1 clock-select bits and the periods they give; doc: instruction cycle counts"""
import os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "29-arduino")
SIM = os.path.join(CH, "sim", "simrun")
tmp = tempfile.mkdtemp(); fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + str(extra)[:1200])); fails += not ok
def sh(*a, **k): return subprocess.run(a, capture_output=True, text=True, **k)
def build(src, name=None, *defs, source_dir=HERE):
    name = name or os.path.basename(src)[:-4]
    d = [x for dd in defs for x in ("--defsym", dd)]
    r = sh("llvm-mc", "-filetype=obj", "-triple=avr", "-mcpu=atmega328p", "-I", CH, *d, "-o", os.path.join(tmp, name + ".o"), os.path.join(source_dir, src))
    assert r.returncode == 0, r.stderr
    r = sh("ld.lld", "--image-base=0", "-T", os.path.join(CH, "link.ld"), "-e", "__vectors", "-o", os.path.join(tmp, name + ".elf"), os.path.join(tmp, name + ".o"))
    assert r.returncode == 0, r.stderr
    return os.path.join(tmp, name + ".elf")
def sim(elf, *args): return sh(SIM, elf, *args).stdout
if not os.path.exists(SIM): sys.exit("build the simulator first: make -C ../../../chapters/29-arduino")

# ex1
t = sim(build("ex1-blink-timer.asm"), "--max", "3.2s")
e = [(float(m.group(1)), m.group(2)) for m in re.finditer(r"\[\s*([0-9.]+) ms\] LED B5 (on|off)", t)][1:]
check(len(e) == 6 and all(abs(b[0] - a[0] - 500) < 0.01 for a, b in zip(e, e[1:])) and e[0][1] == "on",
      "ex1: the LED toggles every 500 ms (on at 500, off at 1000, ...), from the Timer 1 interrupt", t)
# ex2
elf = build("ex2-echo.asm")
t = sim(elf, "--max", "200ms", "--send", "10ms", "hello\n")
check('tx "hello"' in t, "ex2: simavr: the bytes sent to the serial port come back", t)
sys.path.insert(0, CH)
if sh("which", "qemu-system-avr").returncode == 0:
    from qemu_avr import Avr
    sh("llvm-objcopy", "-O", "binary", elf, os.path.join(tmp, "echo.bin"))
    import time
    with Avr(os.path.join(tmp, "echo.bin")) as m:
        time.sleep(0.3); m.send(b"Zebra 123\n"); out = m.read_until(b"123\n", 3)
        check(out == b"Zebra 123\n", "ex2: QEMU: the bytes sent to the emulated serial port come back", out)
# ex3
sh("llvm-mc", "-filetype=obj", "-triple=avr", "-mcpu=atmega328p", "-I", CH, "--defsym", "LED=0", "--defsym", "BUTTON=3", "-o", os.path.join(tmp, "r3.o"), os.path.join(CH, "reaction.asm"))
sh("ld.lld", "--image-base=0", "-T", os.path.join(CH, "link.ld"), "-e", "__vectors", "-o", os.path.join(tmp, "r3.elf"), os.path.join(tmp, "r3.o"))
t = sim(os.path.join(tmp, "r3.elf"), "--max", "6s", "--led", "B0", "--button", "D3", "--press", "100ms", "30ms", "--press", "4000ms", "30ms")
check("LED B0 on" in t and re.search(r'tx "Reaction: \d+ ms"', t), "ex3: the reaction timer with --defsym LED=0 --defsym BUTTON=3 uses pins B0 (Uno 8) and D3 (Uno 3)", t)
# ex4
t = sim(build("ex4-cycles.asm"))
check("end: sleeping after 5014 cycles" in t, "ex4: the delay loop program takes 5014 cycles, as computed by hand", t)
# ex5
t = sim(build("ex5-squares.asm"))
check('tx "0 1 4 9 16 25 36 49 64 81"' in t, "ex5: the squares table is read from flash with lpm and printed", t)
# challenge
t = sim(build("challenge-morse.asm"), "--max", "5s")
e = [(float(m.group(1)), m.group(2)) for m in re.finditer(r"\[\s*([0-9.]+) ms\] LED B5 (on|off)", t)][1:]
units = [1, 1, 1, 1, 1, 3, 3, 1, 3, 1, 3, 3, 1, 1, 1, 1, 1]
model = []; at = 0
model.append((0.0, "on"))
for i, u in enumerate(units):
    at += u * 100; model.append((float(at), "off" if i % 2 == 0 else "on"))
check(len(e) == len(model) and all(a[1] == b[1] and abs(a[0] - b[0]) < 1.5 for a, b in zip(e, model)),
      f"challenge: SOS: {len(e)} LED edges, each within 1.5 ms of the model's (dot 100 ms, dash 300 ms, gaps 100 and 300 ms)", (e, model))
# doc 2: the clock-select bits
want = {1: 0.625, 2: 5.0, 3: 40.0, 4: 160.0, 5: 640.0}        # ms: 10000 * prescaler / 16 MHz, prescaler 1, 8, 64, 256, 1024
for bits, period in want.items():
    elf = build("doc-prescale.asm", f"pre{bits}", f"CSBITS={bits}", "PERIOD=9999")
    t = sim(elf, "--max", "4s")
    e = [float(m.group(1)) for m in re.finditer(r"\[\s*([0-9.]+) ms\] LED B5", t)][1:]
    gaps = [b - a for a, b in zip(e, e[1:])]
    check(len(gaps) >= 3 and all(abs(g - period) < 0.01 for g in gaps[1:]), f"doc: CS12:CS10 = {bits:03b}: the LED toggles every {period} ms (prescaler {[1, 8, 64, 256, 1024][bits - 1]})", gaps[:5])
# doc 3: instruction timing, from running each one 100 times
def cycles(setup, body):
    src = (".include \"avr.inc\"\n.text\n.globl __vectors\n__vectors:\n    jmp reset\nreset:\n    ldi r16, lo8(0x0800)\n    out SP_L, r16\n    ldi r16, hi8(0x0800)\n    out SP_H, r16\n"
           + setup + "\n.rept 100\n" + body + "\n.endr\n    cli\n    sleep\n")
    f = os.path.join(tmp, "cyc.asm"); open(f, "w").write(src)
    elf = build("cyc.asm", "cyc", source_dir=tmp)
    return int(re.search(r"after (\d+) cycles", sim(elf)).group(1))
base = cycles("", "")
table = {
    "nop": (("", "nop"), 1), "ldi": (("", "ldi r17, 1"), 1), "lds": (("", "lds r17, 0x100"), 2), "sts": (("", "sts 0x100, r17"), 2),
    "lpm": (("ldi r30, 0\n ldi r31, 0", "lpm r17, Z"), 3), "sbi": (("", "sbi 0x05, 5"), 2), "cbi": (("", "cbi 0x05, 5"), 2),
    "push": (("", "push r17"), 2), "adiw": (("", "adiw r24, 1"), 2), "mul": (("", "mul r16, r17"), 2),
    "rjmp": (("", "rjmp 1f\n1:"), 2), "jmp": (("", "jmp 1f\n1:"), 3), "rcall, ret and the rjmp the return lands on": (("", "rcall 1f\n    rjmp 2f\n1:  ret\n2:"), 3 + 4 + 2),
    "pop": (("", "pop r17"), 2),
    "brne taken": (("ldi r17, 1\n tst r17", "brne 1f\n1:"), 2), "brne not taken": (("clr r17\n tst r17", "brne 1f\n1:"), 1),
}
for name, ((setup, body), per) in table.items():
    c = (cycles(setup, body) - cycles(setup, "")) / 100
    check(c == per, f"doc: {name} takes {per} cycle{'s' if per != 1 else ''}" + "", c)
# doc 1: the UBRR arithmetic
f, baud = 16_000_000, 115200
for div, want_ubrr, want_err in ((16, 8, -3.5), (8, 16, 2.1)):
    ubrr = round(f / (div * baud) - 1); real = f / (div * (ubrr + 1)); err = (real / baud - 1) * 100
    check(ubrr == want_ubrr and abs(err - want_err) < 0.06, f"doc: 115200 baud at 16 MHz with divisor {div}: UBRR0 = {ubrr}, real speed {real:.0f} baud, error {err:+.1f} %")
ubrr = round(f / (16 * 9600) - 1)
check(ubrr == 103 and abs((f / (16 * (ubrr + 1)) / 9600 - 1) * 100 - 0.16) < 0.01, "doc: 9600 baud: UBRR0 = 103, error +0.2 %")
# the broken program and its solution (debugging/29-vector-off-by-one)
DBG = os.path.join(HERE, "..", "..", "..", "debugging")
def build_dbg(path, name):
    r = sh("llvm-mc", "-filetype=obj", "-triple=avr", "-mcpu=atmega328p", "-I", CH, "-o", os.path.join(tmp, name + ".o"), path)
    if r.returncode: return r.stderr
    sh("ld.lld", "--image-base=0", "-T", os.path.join(CH, "link.ld"), "-e", "__vectors", "-o", os.path.join(tmp, name + ".elf"), os.path.join(tmp, name + ".o"))
    return None
err = build_dbg(os.path.join(DBG, "broken", "29-vector-off-by-one", "broken.asm"), "broken")
t = sim(os.path.join(tmp, "broken.elf"), "--max", "200ms")
m = re.search(r'tx \(no newline yet\) "(R+)"', t)
check(err is None and m is not None and len(m.group(1)) > 100 and "LED B5 on" not in t, "broken: only the first letter of the title comes out, again and again, and the game never starts", t[:300])
err = build_dbg(os.path.join(DBG, "solutions", "29-vector-off-by-one", "fixed.asm"), "fixed")
t = sim(os.path.join(tmp, "fixed.elf"), "--max", "300ms")
check(err is None and 'tx "Reaction timer"' in t and 'tx "Press the button to start."' in t, "fixed: prints the title and waits for the button", t)
broken_src = open(os.path.join(DBG, "broken", "29-vector-off-by-one", "broken.asm")).read()
checked = broken_src.replace(".macro vector n, label              ; one entry of the interrupt vector table: a two-word jump (4 bytes)\n    jmp \\label\n.endm",
    ".macro vector n, label\n.if (. - __vectors) != (\\n) * 4\n    .error \"vector \\n is at the wrong address\"\n.endif\n    jmp \\label\n.endm")
open(os.path.join(tmp, "checked.asm"), "w").write(checked)
r = sh("llvm-mc", "-filetype=obj", "-triple=avr", "-mcpu=atmega328p", "-I", CH, "-o", os.path.join(tmp, "checked.o"), os.path.join(tmp, "checked.asm"))
check("vector 11 is at the wrong address" in r.stderr, "solution: with the checking vector macro the broken table does not assemble: vector 11 is at the wrong address", r.stderr)
import shutil; shutil.rmtree(tmp)
print("pass" if not fails else f"{fails} FAILED"); sys.exit(1 if fails else 0)
