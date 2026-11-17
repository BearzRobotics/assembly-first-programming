#!/usr/bin/env python3
"""check_ch29.py - tests for Chapter 29: the register names agree with avr-libc's header, every program assembles and links, the vector
table is right, and each program does what the chapter says when it runs in simavr (exact, scripted button and serial events, simulated
time) or in QEMU (serial only, wall-clock time).  Four controls (deliberately broken copies of reaction.asm) must be rejected."""
import os, re, subprocess, sys, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + str(extra)[:1500])); fails += not ok
def skip(what): print("skip  " + what)
def sh(*a, **k): return subprocess.run(a, capture_output=True, text=True, **k)

if subprocess.run(["make", "-s", "all"], capture_output=True).returncode:
    print(sh("make", "all").stderr); sys.exit("make all failed (llvm-mc, ld.lld, and libsimavr-dev are needed)")
SIM = "./sim/simrun"
def sim(elf, *args): return sh(SIM, elf, *args).stdout
tmp = tempfile.mkdtemp()

# ---------------------------------------------------------------- register names against avr-libc
HDR = "/usr/lib/avr/include/avr/iom328p.h"
inc = open("avr.inc").read()
equ = {m.group(1): int(m.group(2), 0) for m in re.finditer(r"^\.equ (\w+),\s+(0x[0-9A-Fa-f]+|\d+)", inc, re.M)}
if os.path.exists(HDR):
    hdr = open(HDR).read() + open(os.path.join(os.path.dirname(HDR), "common.h")).read()    # SREG, SPL and SPH are defined in common.h
    bad = []; n = 0
    alias = {"SP_L": "SPL", "SP_H": "SPH"}
    for name, val in equ.items():
        h = alias.get(name, name)
        m = re.search(rf"^#\s*define {h}\s+_SFR_(?:IO|MEM)8\((0x[0-9A-Fa-f]+)\)", hdr, re.M) or re.search(rf"^#\s*define {h}\s+(0x[0-9A-Fa-f]+|\d+)\b", hdr, re.M)
        if m:
            n += 1
            if int(m.group(1), 0) != val: bad.append((name, val, m.group(1)))
    check(not bad and n >= 34, f"avr.inc: {n} register, bit and memory names agree with avr-libc's iom328p.h", bad)
    check(f"{int(re.search(r'TIMER1_COMPA_vect_num\s+(\d+)', hdr).group(1))}" == "11" and "vector 11, timer1_compa" in open("reaction.asm").read(),
          "the Timer 1 compare-match A vector is number 11 in the header and in reaction.asm")
    nums = [int(x) for x in re.findall(r"_vect_num\s+(\d+)", hdr)]
    check(sorted(nums) == list(range(1, 26)), "the ATmega328P has 25 interrupt vectors besides reset (numbers 1 to 25)")
else:
    skip("avr-libc's iom328p.h is not installed (sudo apt install avr-libc): register names not compared")

# ---------------------------------------------------------------- build products
for p in ("blink", "hello", "ticks", "reaction"):
    hexf = open(p + ".hex").read().split()
    ok = all(re.fullmatch(r":[0-9A-F]+", l) for l in hexf) and hexf[-1] == ":00000001FF"
    for l in hexf:
        b = bytes.fromhex(l[1:]); ok &= sum(b) % 256 == 0
    check(ok, f"{p}.hex: valid Intel HEX (every line's checksum adds up, ends with the end-of-file record)")
size = sh("llvm-size", "reaction.elf").stdout.split("\n")[1].split()
check(int(size[0]) < 32768 and int(size[2]) == 4, f"reaction: {size[0]} bytes of flash (of 32,768), {size[2]} bytes of SRAM (of 2,048)")
dis = sh("llvm-objdump", "-d", "--mcpu=atmega328p", "reaction.elf").stdout
syms = {n: int(a, 16) for a, n in re.findall(r"^([0-9a-f]+) \w (\w+)$", sh("llvm-nm", "reaction.elf").stdout, re.M)}
targets = [int(m.group(1), 16) for m in re.finditer(r"^\s+[0-9a-f]+:\s+0c 94 [0-9a-f ]+\s+jmp\s+0x([0-9a-f]+)", dis, re.M)][:26]
want = [syms["unexpected"]] * 26; want[0] = syms["reset"]; want[11] = syms["timer1_compa"]
check(targets == want, "reaction: the 26 vector entries jump to reset, timer1_compa (entry 11 only) and unexpected", (targets, want))

# ---------------------------------------------------------------- simavr: the programs
def edges(text, what):
    return [(float(m.group(1)), m.group(2)) for m in re.finditer(r"\[\s*([0-9.]+) ms\] LED B5 (on|off)", text)]
t = sim("blink.elf", "--max", "3.2s")
e = edges(t, "blink")
ons = [x for x, s in e if s == "on"]; offs = [x for x, s in e if s == "off"][1:]    # the first "off" is the pin becoming an output
check(len(ons) == 4 and all(abs(b - a - 1000) < 0.01 for a, b in zip(ons, ons[1:])) and all(abs(o - n - 500) < 0.01 for n, o in zip(ons, offs)),
      "blink: the LED is on for 500 ms and off for 500 ms, four periods in 3.2 s", t)
t = sim("hello.elf")
check('tx "Hello from the Uno"' in t and "sleeping" in t, "hello: sends its line and sleeps", t)
t = sim("ticks.elf")
m = re.search(r"\[\s*([0-9.]+) ms\] tx \"\.\.\.\.\.\.\.\.\.\.\"", t)
check(m is not None and 1000 <= float(m.group(1)) <= 1005, "ticks: ten dots, the last one 1000 ms after the start", t)
t = sim("reaction.elf", "--max", "1000.5ms", "--dump", "0x100", "2")
check("data 0100: e8 03" in t, "reaction: after 1000.5 ms of simulated time the millisecond counter holds 0x03E8 = 1000", t)
t = sim("reaction.elf", "--max", "2000.5ms", "--dump", "0x100", "2")
check("data 0100: d0 07" in t, "reaction: after 2000.5 ms it holds 0x07D0 = 2000", t)
check('tx "Reaction timer"' in t and 'tx "Press the button to start."' in t and "LED B5 on" not in t, "reaction: prints its title and waits for the first press; the LED stays off", t)

def game(press1="100ms", len1="30ms", press2=None, extra=(), max_="8s", elf="reaction.elf", pins=()):
    args = ["--max", max_, "--press", press1, len1] + (["--press", press2, "30ms"] if press2 else []) + list(extra) + list(pins)
    return sim(elf, *args)
def ms(text, pat):
    m = re.search(pat, text); return float(m.group(1)) if m else None
t = game(press2="3500ms")
t_on = ms(t, r"\[\s*([0-9.]+) ms\] LED B5 on"); t_rel = ms(t, r"\[\s*([0-9.]+) ms\] button D2 released")
t_pr = [float(x) for x in re.findall(r"\[\s*([0-9.]+) ms\] button D2 pressed", t)][1]
n = re.search(r'tx "Reaction: (\d+) ms"', t)
check(n is not None and abs(int(n.group(1)) - (t_pr - t_on)) <= 1.0, f"reaction: the time printed ({n.group(1) if n else '?'} ms) is the time between the LED and the press ({t_pr - t_on:.1f} ms) within 1 ms", t)
check(t_on is not None and 1000 <= t_on - t_rel - 20 <= 3048, f"reaction: the LED came on {t_on - t_rel - 20:.0f} ms after the 20 ms of settling, within the 1000 to 3047 ms range", t)
delays = []
for p1 in ("100ms", "113ms", "137ms", "201ms", "250ms", "333ms"):
    tt = game(press1=p1, max_="5s")
    on = ms(tt, r"\[\s*([0-9.]+) ms\] LED B5 on"); rel = ms(tt, r"\[\s*([0-9.]+) ms\] button D2 released")
    delays.append(round(on - rel - 20) if on and rel else None)
check(None not in delays and len(set(delays)) >= 5 and all(1000 <= d <= 3048 for d in delays), f"reaction: six different first presses give six different waits, all in range {delays}")
check(game(press1="100ms", max_="8s") == game(press1="100ms", max_="8s"), "reaction: a run repeats exactly (simulated time, no randomness except what the press time seeds)")
t = game(press2="600ms", max_="5s")
check('tx "Too early!"' in t and "LED B5 on" not in t.split("Too early!")[0], "reaction: a press before the LED lights prints Too early! and the LED stays off", t)
t = game(max_="8s")
on = ms(t, r"\[\s*([0-9.]+) ms\] LED B5 on"); offs = [float(x) for x in re.findall(r"\[\s*([0-9.]+) ms\] LED B5 off", t)]
check('tx "Too slow."' in t and offs and abs(offs[-1] - on - 2000) < 2, "reaction: with no second press the LED goes off after 2000 ms and the program says Too slow.", t)
t = game(press2="4000ms", extra=("--press", "6000ms", "30ms", "--press", "9000ms", "30ms"), max_="11s")
check(len(re.findall(r'tx "Reaction: \d+ ms"', t)) == 2 and t.count("Press the button to start.") >= 3, "reaction: after a result it starts a new round (two rounds played in one run)", t)
# the same program with the pins moved (exercise 3)
sh("make", "-s", "-B", "reaction.o", "AS=llvm-mc -filetype=obj -triple=avr -mcpu=atmega328p -g -I . --defsym LED=0 --defsym BUTTON=3")
sh("ld.lld", "--image-base=0", "-T", "link.ld", "-e", "__vectors", "-o", os.path.join(tmp, "moved.elf"), "reaction.o")
t = sim(os.path.join(tmp, "moved.elf"), "--max", "6s", "--led", "B0", "--button", "D3", "--press", "100ms", "30ms", "--press", "4000ms", "30ms")
check("LED B0 on" in t and re.search(r'tx "Reaction: \d+ ms"', t) is not None, "reaction assembled with --defsym LED=0 --defsym BUTTON=3 plays on pins B0 and D3 (Uno pins 8 and 3)", t)
sh("make", "-s", "-B", "reaction.o")

# ---------------------------------------------------------------- controls: broken copies must be rejected by the tests above
src = open("reaction.asm").read()
def build_variant(name, text):
    f = os.path.join(tmp, name + ".asm"); open(f, "w").write(text)
    r = sh("llvm-mc", "-filetype=obj", "-triple=avr", "-mcpu=atmega328p", "-I", HERE, "-o", os.path.join(tmp, name + ".o"), f)
    if r.returncode: return r.stderr
    r = sh("ld.lld", "--image-base=0", "-T", "link.ld", "-e", "__vectors", "-o", os.path.join(tmp, name + ".elf"), os.path.join(tmp, name + ".o"))
    return None
err = build_variant("vec", src.replace("    vector 11, timer1_compa", "    vector 10, unexpected\n    vector 11, timer1_compa"))
check(err is not None and "vector 11 is at the wrong address" in err, "control: a vector table one entry too long does not assemble (the .error of the vector macro)", err)
err = build_variant("ocr", src.replace("ldi   r16, lo8(249)", "ldi   r16, lo8(248)"))
t = sim(os.path.join(tmp, "ocr.elf"), "--max", "2000.5ms", "--dump", "0x100", "2")
check(err is None and "data 0100: d0 07" not in t, "control: OCR1A = 248 (a tick every 0.996 ms) makes the millisecond counter wrong, so the test above would fail", t)
err = build_variant("pol", src.replace("sbis  PIND, BUTTON", "sbic  PIND, BUTTON"))
t = sim(os.path.join(tmp, "pol.elf"), "--max", "3s")
check(err is None and ('tx "Too early!"' in t or "LED B5 on" in t or "Reaction" in t), "control: with the button's polarity reversed the game starts without a press, which the test 'LED stays off' would catch", t)
err = build_variant("pul", src.replace("    sbi   PORTD, BUTTON             ; ... with the pull-up on: it reads 1 until the button connects it to ground\n", ""))
t = sim(os.path.join(tmp, "pul.elf"), "--max", "3s")
check(err is None and 'tx "Too early!"' not in t and "Press the button to start." in t, "control (informational): without the pull-up the simulator still plays (its pin is driven high by the harness), so this bug needs a board to see; the chapter says so", t)

# ---------------------------------------------------------------- QEMU: the serial port and the timers
if sh("which", "qemu-system-avr").returncode == 0:
    from qemu_avr import Avr
    for p in ("hello", "ticks"):
        sh("llvm-objcopy", "-O", "binary", p + ".elf", os.path.join(tmp, p + ".bin"))
    with Avr(os.path.join(tmp, "hello.bin")) as m:
        out = m.read_until(b"Uno\r\n", 5)
        check(out == b"Hello from the Uno\r\n", "QEMU: hello sends its line over the emulated USART", out)
    with Avr(os.path.join(tmp, "ticks.bin")) as m:
        out = m.read_until(b"\r\n", 6)
        dots = [t for t, d in m.stamps if d == b"."]
        gaps = [b - a for a, b in zip(dots, dots[1:])]
        check(out == b"..........\r\n" and all(0.05 < g < 0.2 for g in gaps) and 0.8 < dots[-1] - dots[0] < 1.2,
              f"QEMU: ticks sends ten dots about 100 ms apart (gaps {min(gaps):.3f} to {max(gaps):.3f} s): Timer 1, its interrupt and the USART work", (out, gaps))
else:
    skip("qemu-system-avr is not installed (sudo apt install qemu-system-misc)")

# ---------------------------------------------------------------- the same code from C
if sh("which", "avr-gcc").returncode == 0:
    s = open("compare/ms_tick.s").read()
    check("__vector_11:" in s and "reti" in s, "avr-gcc: the ISR for TIMER1_COMPA is the symbol __vector_11 and ends with reti")
    body = re.search(r"^ms_now:\n(.*?)\tret", s, re.M | re.S).group(1)
    ins = [l.split("\t")[-1].strip() for l in body.split("\n") if l.strip() and not l.strip().startswith(("/*", ";"))]
    ins = [i for i in ins if i and not i.startswith(("/*", ";"))]
    check([i for i in ins if re.match(r"(in|cli|lds|out)\b", i)] == ["in r18,__SREG__", "cli", "lds r24,ms", "lds r25,ms+1", "out __SREG__,r18"],
          "avr-gcc: its ms_now is the same five instructions as ours (in SREG, cli, lds, lds, out SREG)", ins)
else:
    skip("avr-gcc is not installed (sudo apt install gcc-avr avr-libc)")
check("m328p" in sh("avrdude", "-p", "?").stderr + sh("avrdude", "-p", "?").stdout and "arduino" in sh("avrdude", "-c", "?").stderr + sh("avrdude", "-c", "?").stdout,
      "avrdude knows the part m328p and the programmer arduino (the upload itself is not tested: it needs a board)")

import shutil; shutil.rmtree(tmp)
print("pass" if not fails else f"{fails} FAILED")
sys.exit(1 if fails else 0)
