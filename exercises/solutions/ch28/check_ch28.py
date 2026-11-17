#!/usr/bin/env python3
"""check_ch28.py - build and check the Chapter 28 exercise solutions. Needs QEMU, OVMF, llvm-mc and ld (run from anywhere)."""
import os, re, struct, subprocess, sys, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "28-uefi")
sys.path.insert(0, CH)
import qemu_uefi
from qemu_uefi import run
tmp = tempfile.mkdtemp()
fails = 0


def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra))
    fails += not ok


def build(src, directory=HERE, subsystem=10):
    base = os.path.splitext(os.path.basename(src))[0]
    obj, efi = os.path.join(tmp, base + ".o"), os.path.join(tmp, base + ".efi")
    subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-pc-windows-msvc", "-I", CH, "-o", obj, os.path.join(directory, src)], check=True)
    subprocess.run(["ld", "-m", "i386pep", "--subsystem", str(subsystem), "-e", "efi_main", "-o", efi, obj], check=True)
    return efi


# ex1: colour
out = run(build("ex1-color.asm"))
raw = qemu_uefi.last_raw.decode("latin1")
check(out == "yellow on blue\nback to normal\n", "ex1: both lines are printed", out)
sgr = re.findall(r"\x1b\[([0-9;]*)m", raw)
check(any("33" in s.split(";") or "93" in s.split(";") for s in sgr) and any("44" in s.split(";") for s in sgr),
      "ex1: the console was told yellow (33) on blue (44): the colour codes are on the serial line", repr(sgr))

# ex2: the time
out = run(build("ex2-time.asm"))
m = re.fullmatch(r"Date: (\d{4})-(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\n", out)
check(m is not None, "ex2: prints Date: YYYY-MM-DD HH:MM:SS", out)
if m:
    now = time.gmtime()
    guest = time.struct_time((int(m[1]), int(m[2]), int(m[3]), int(m[4]), int(m[5]), int(m[6]), 0, 0, 0))
    check(abs(time.mktime(guest) - time.mktime(now)) < 120, "ex2: the guest clock agrees with this computer's UTC clock to within two minutes", f"{out} vs {time.strftime('%F %T', now)}")

# ex3: the largest conventional region, checked against what info.efi counts
out = run(build("ex3-largest.asm"))
m = re.fullmatch(r"Largest Conventional region: starts at (0x[0-9a-f]+), (\d+) pages\n", out)
check(m is not None, "ex3: prints the start and the size of the largest Conventional region", out)
info = run(build("info.asm", CH), [("Press any key", " ")])
conv = re.search(r"^Conventional +(\d+) regions, (\d+) pages$", info, re.M)
check(bool(m and conv) and 0 < int(m[2]) <= int(conv[2]) and int(conv[1]) >= 1, "ex3: it is one of the Conventional regions info.efi counts (not larger than their total)", out + info)

# ex4: a cold reset ends QEMU (-no-reboot)
t0 = time.time()
out = run(build("ex4-reset.asm"))
check(out == "about to reset (cold)\n" and time.time() - t0 < 30, "ex4: prints its line, then the reset ends QEMU by itself, in a few seconds", out)

# ex5: five arguments
out = run(build("ex5-sum5.asm"))
check(out == "sum5(1, 2, 3, 4, 5) = 15\n", "ex5: the fifth argument is read from [rsp + 40]: 1+2+3+4+5 = 15", out)

# ex6: the PE headers of hello.efi match the table in ex6-pe-answers.md
hello = build("hello.asm", CH)
d = open(hello, "rb").read()
e = struct.unpack_from("<I", d, 0x3C)[0]
machine = struct.unpack_from("<H", d, e + 4)[0]
magic = struct.unpack_from("<H", d, e + 24)[0]
entry = struct.unpack_from("<I", d, e + 24 + 16)[0]
base = struct.unpack_from("<Q", d, e + 24 + 24)[0]
secalign, filealign = struct.unpack_from("<II", d, e + 24 + 32)
sub = struct.unpack_from("<H", d, e + 24 + 68)[0]
text = open(os.path.join(HERE, "ex6-pe-answers.md")).read()
for what, value in (("e_lfanew", f"0x{e:X}"), ("machine", f"0x{machine:X}"), ("magic", f"{magic:04x}"), ("entry", f"0x{entry:X}"), ("ImageBase", f"0x{base:X}"),
                    ("subsystem", f"**{sub}**"), ("SectionAlignment", f"0x{secalign:X}"), ("FileAlignment", f"0x{filealign:X}")):
    check(value.lower() in text.lower(), f"ex6: the answer file gives the {what} of hello.efi: {value}")
check(entry == 0x1000 and d[e:e + 4] == b"PE\0\0" and d[:2] == b"MZ", "ex6: PE signature at e_lfanew, MZ at the start, entry at 0x1000")
d11 = open(build("hello.asm", CH, subsystem=11), "rb").read()
check(struct.unpack_from("<H", d11, e + 24 + 68)[0] == 11, "doc 3: linking with --subsystem 11 gives 11 in the header")

# documentation exercise experiments
out = run(build("doc-buffer-too-small.asm"))
m = re.fullmatch(r"status: 0x8000000000000005\nsize needed: (\d+) bytes\n", out)
check(m is not None and int(m[1]) % 48 == 0 and int(m[1]) > 0, "doc 1: GetMemoryMap with a size of 0 returns 0x8000000000000005 (EFI_BUFFER_TOO_SMALL) and the size needed", out)
out = run(build("doc-signature.asm"))
check(out == "signature as text: IBI SYST\nsignature as a number: 0x5453595320494249\nheader size: 120\n", "doc 2: the System Table signature is IBI SYST (0x5453595320494249)", out)

# independent challenge: the shell
shell = build("challenge-shell.asm")
P = "> "
out = run(shell, [(P, "help\r"), (P, "mod 12\r"), (P, "mod 2\r"), (P, "mod 17\r"), (P, "mod 8\r"), (P, "mod 13\r"), (P, "mod 3x\r"), (P, "xyz\r"),
                  (P, "foo\x7f\x7f\x7f\r"), (P, "time\r"), (P, "mem\r"), (P, "off\r")])
want = ["OSE shell. Type help.", "> help", "commands: help time mem mod N off", "> mod 12", "Modifier: 0", "> mod 2", "Score must be 3 to 18.",
        "> mod 17", "Modifier: +1", "> mod 8", "Modifier: -1", "> mod 13", "Modifier: +1", "> mod 3x", "Score must be 3 to 18.", "> xyz", "Unknown command."]
lines = out.split("\n")
check(lines[:len(want)] == want, "challenge: help, mod (the rule at 12, 2, 17, 8, 13, 3x), and an unknown command", "\n".join(lines[:len(want) + 2]))
check(re.search(r"^> foo\x08 \x08\x08 \x08\x08 \x08$", out, re.M) is not None, "challenge: Backspace erases three characters, and the empty line that follows just asks again", repr(out))
check(re.search(r"^> time\n\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$", out, re.M) is not None, "challenge: time prints a date and a time", out)
mib = re.search(r"Usable memory \(Conventional\): (\d+) MiB", info)
check(mib is not None and f"> mem\n{mib[1]} MiB usable\n" in out, f"challenge: mem agrees with info.efi ({mib[1] if mib else '?'} MiB)", out)
check(out.rstrip().endswith("> off"), "challenge: off powers the machine off (QEMU exits)", out[-60:])

# the broken program and its fix
root = os.path.join(HERE, "..", "..", "..", "debugging")
out = run(build("broken.asm", os.path.join(root, "broken", "28-sysv-registers")))
check("!!!! X64 Exception Type - 0D(#GP - General Protection)" in out and "Hello from UEFI!" not in out,
      "broken: the firmware reports a general-protection fault and the message never appears", out[:300])
good = run(build("fixed.asm", os.path.join(root, "solutions", "28-sysv-registers")))
m = re.fullmatch(r"Hello from UEFI!\nimage handle: (0x[0-9a-f]+)\n", good)
check(m is not None, "fixed: prints the message and the image handle", good)
rcx = re.search(r"RCX - ([0-9A-F]{16})", out)
check(bool(m and rcx) and int(rcx[1], 16) == int(m[1], 16), "the RCX in the fault report is the image handle that efi_main was given: nothing set rcx for OutputString",
      f"{rcx[1] if rcx else None} vs {m[1] if m else None}")
print("pass" if not fails else f"{fails} FAILED")
sys.exit(1 if fails else 0)
