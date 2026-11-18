#!/usr/bin/env python3
"""check_uefi.py - tests for Chapter 28: every program is a valid UEFI application (PE32+, subsystem 10), and each does what the
chapter says when it runs in QEMU under OVMF (keys typed through the serial port, output read from it)."""
import os, re, struct, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
from qemu_uefi import run
fails = 0


def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra))
    fails += not ok


subprocess.run(["make", "-s", "all"], check=True)

# ---- the files are what the firmware expects
for name in ("hello", "info", "modifier"):
    d = open(name + ".efi", "rb").read()
    e = struct.unpack_from("<I", d, 0x3C)[0]
    machine, nsec = struct.unpack_from("<HH", d, e + 4)
    magic = struct.unpack_from("<H", d, e + 24)[0]
    subsystem = struct.unpack_from("<H", d, e + 24 + 68)[0]
    check(d[:2] == b"MZ" and d[e:e + 4] == b"PE\0\0" and machine == 0x8664 and magic == 0x20B and subsystem == 10,
          f"{name}.efi: MZ, then PE, machine x86-64 (0x8664), PE32+ (0x20b), subsystem 10 (EFI application)")

# ---- hello
out = run("hello.efi")
check(out.strip() == "Hello, firmware!", "hello prints its line", out)

# ---- info: who made the firmware, the revision, the memory map
out = run("info.efi", [("Press any key", " ")])
check(out.startswith("UEFI information\nFirmware vendor:   "), "info: title and vendor line", out)
check(re.search(r"^Firmware vendor:   \S.*$", out, re.M) is not None, "info: the vendor name from the System Table is not empty", out)
check(re.search(r"^Firmware revision: 0x[0-9a-f]+$", out, re.M) is not None, "info: firmware revision in hexadecimal", out)
check(re.search(r"^UEFI revision:     2\.\d+\.\d$", out, re.M) is not None, "info: UEFI revision 2.x.y", out)
m = re.search(r"^Memory map: (\d+) descriptors of 48 bytes$", out, re.M)
check(m is not None and int(m.group(1)) > 20, "info: a memory map with more than 20 descriptors of 48 bytes", out)
rows = re.findall(r"^(\w+) +(\d+) regions, (\d+) pages$", out, re.M)
check(sum(int(r[1]) for r in rows) <= int(m.group(1)) if m else False, "info: the counts by type add up to no more than the descriptors", out)
conv = [r for r in rows if r[0] == "Conventional"]
mib = re.search(r"^Usable memory \(Conventional\): (\d+) MiB$", out, re.M)
check(bool(conv) and mib is not None and int(mib.group(1)) == int(conv[0][2]) // 256 and 100 < int(mib.group(1)) < 256,
      "info: usable memory is the Conventional pages / 256 in MiB, and fits the 256 MiB machine", out)
check(out.rstrip().endswith("Press any key to power off."), "info: asks for a key, then powers off (QEMU exits on its own)", out)
out2 = run("info.efi", [("Press any key", " ")])
check(out2 == out, "info: two runs print exactly the same (the memory map is deterministic here)", out2)
big = run("info.efi", [("Press any key", " ")], memory=512)
mib2 = re.search(r"^Usable memory \(Conventional\): (\d+) MiB$", big, re.M)
check(mib2 is not None and int(mib2.group(1)) > int(mib.group(1)) + 200, "info: with -m 512 the usable memory is larger by about 256 MiB", big)

# ---- modifier
MOD = {**{s: "-1" for s in range(3, 9)}, **{s: "0" for s in range(9, 13)}, **{s: "+1" for s in range(13, 19)}}
P = "Score (3-18, q quits)"


def modifier_session(efi, keys):
    return run(efi, [(P, k) for k in keys])


def modifier_failures(efi):
    bad = []
    valid = list(range(3, 19))
    out = modifier_session(efi, [f"{s}\r" for s in valid] + ["q"])
    got = re.findall(r"Score \(3-18, q quits\): (\d+)\nModifier: ([-+0-9]+)\n", out)
    if got != [(str(s), MOD[s]) for s in valid]:
        bad.append("the modifiers of 3..18 are wrong:\n" + out)
    out = modifier_session(efi, ["2\r", "19\r", "0\r", "99\r", "\r", "q"])
    if out.count("Score must be 3 to 18.") != 5:
        bad.append("2, 19, 0, 99 and an empty line should each be refused:\n" + out)
    out = modifier_session(efi, ["1x7\r", "q"])
    if "Score (3-18, q quits): 17\nModifier: +1" not in out:
        bad.append("a non-digit key (x) should be ignored:\n" + out)
    out = modifier_session(efi, ["9\x7f3\r", "123\r", "q"])
    if "Score (3-18, q quits): 9\b \b3\nModifier: -1" not in out:
        bad.append("Backspace should remove the last digit (9, Backspace, 3 is 3):\n" + repr(out))
    if "Score (3-18, q quits): 12\nModifier: 0" not in out:
        bad.append("a third digit should be ignored (123 is read as 12):\n" + out)
    if not out.rstrip().endswith("Bye."):
        bad.append("q should say goodbye and power off:\n" + out)
    return bad


bad = modifier_failures("modifier.efi")
check(not bad, "modifier: every score 3-18, the refusals, the ignored key, Backspace, the third digit, and q", "\n".join(bad))
bad = modifier_failures("modifier_bug.efi")
check(bool(bad), "control: modifier_bug.efi (the boundary at 12 is wrong) is caught by the same tests")

print("pass" if not fails else f"{fails} FAILED")
sys.exit(1 if fails else 0)
