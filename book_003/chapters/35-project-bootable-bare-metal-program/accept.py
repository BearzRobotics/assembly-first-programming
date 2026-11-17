#!/usr/bin/env python3
"""accept.py - the acceptance test of Project 5.  It runs ANY Multiboot kernel under QEMU, headless, and checks its serial output
against the specification in section 35.2.  The reference kernel passes; so must yours.

    python3 accept.py zig-out/bin/bm.elf          run the checks, print one line per check, exit 0 if all pass
    python3 accept.py KERNEL --quiet              only the verdict

QEMU is started the same way every time: TCG emulator (no KVM: the same instructions on every machine), the `pc` machine, the
`qemu64` CPU model, `-m 64` and then `-m 128`, no default devices, no display, no reboot (a triple fault stops QEMU instead of
restarting the kernel forever), and the isa-debug-exit device on port 0xF4 so that the kernel can end the run."""
import os, re, subprocess, sys, tempfile

TIMEOUT = 20            # seconds per run: the reference kernel needs about one second
LIMIT = 65536           # bytes of serial output that are looked at: a kernel stuck in a loop must not fill the disk


def run_qemu(kernel, mem):
    with tempfile.TemporaryDirectory() as d:
        serial = os.path.join(d, "serial.txt")
        cmd = ["qemu-system-x86_64", "-accel", "tcg", "-machine", "pc", "-cpu", "qemu64", "-m", str(mem), "-nodefaults",
               "-display", "none", "-no-reboot", "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04",
               "-kernel", kernel, "-serial", "file:" + serial]
        p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        try:
            p.wait(timeout=TIMEOUT)
            timed_out = False
        except subprocess.TimeoutExpired:
            p.kill(); p.wait(); timed_out = True
        err = p.stderr.read().decode(errors="replace")
        with open(serial, "rb") as f:
            text = f.read(LIMIT).decode(errors="replace").replace("\r\n", "\n")
        return text, (None if timed_out else p.returncode), err


HEX = r"0x([0-9a-f]+)"
SPEC = [      # (name, regex): the lines that must appear, in this order; other lines that start with "bm: " may appear between them
    ("boot banner", r"bm: boot ok"),
    ("multiboot magic", r"bm: multiboot magic=" + HEX),
    ("cpu vendor", r"bm: cpu vendor=(\S{12})"),
    ("control register 0", r"bm: cr0=" + HEX + r" paging=(on|off)"),
    ("memory map", r"bm: mem usable=(\d+) KiB regions=(\d+)"),
    ("gdt", r"bm: gdt loaded cs=" + HEX + r" ds=" + HEX),
    ("memory test", r"bm: memtest " + HEX + r"\.\." + HEX + r" ok"),
    ("idt", r"bm: idt loaded"),
    ("divide error", r"bm: exception 0 \(divide error\) eip=" + HEX),
    ("recovery", r"bm: recovered"),
    ("paging on", r"bm: paging on cr3=" + HEX),
    ("page fault", r"bm: page fault addr=" + HEX + r" err=" + HEX + r" mapped"),
    ("paging ok", r"bm: paging ok"),
    ("done", r"bm: done"),
]


def check(kernel, mem):
    """Return (problems, transcript) for one run."""
    text, status, err = run_qemu(kernel, mem)
    problems = []
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    for l in lines:
        if not l.startswith("bm: "):
            problems.append(f"line without the 'bm: ' prefix: {l[:60]!r}")
            break
    got = {}
    pos = 0
    for name, rx in SPEC:
        m = None
        while pos < len(lines):
            m = re.fullmatch(rx, lines[pos])
            pos += 1
            if m:
                break
        if not m:
            problems.append(f"missing or out of order: {name} (expected a line like {rx!r})")
            break
        got[name] = m.groups()
    if status is None:
        problems.append(f"no exit within {TIMEOUT} s (a hang, or a loop of faults)")
    elif status != 1:
        problems.append(f"QEMU exited with status {status}; a kernel that finishes writes 0 to port 0xF4, which gives status 1")
    if problems:
        return problems, text
    # the values
    h = lambda n, i: int(got[n][i], 16)
    if h("multiboot magic", 0) != 0x2BADB002:
        problems.append("the Multiboot magic must be 0x2badb002")
    cr0 = h("control register 0", 0)
    if not cr0 & 1 or got["control register 0"][1] != "off" or cr0 & 0x80000000:
        problems.append(f"cr0 at boot: protected mode (bit 0) on and paging (bit 31) off; got {cr0:#x}")
    usable, regions = int(got["memory map"][0]), int(got["memory map"][1])
    # a PC has RAM at 0..640 KiB and from 1 MiB; the 384 KiB between is never usable: so usable < RAM - 384 KiB; and a few
    # MiB at the very top belong to the firmware tables, so usable > RAM - 4 MiB
    if not (mem * 1024 - 4096 < usable <= mem * 1024 - 384):
        problems.append(f"usable memory {usable} KiB is not plausible for -m {mem} (expected between {mem*1024-4096} and {mem*1024-384})")
    if regions < 3:
        problems.append(f"the memory map of a PC has at least 3 entries, the kernel reported {regions}")
    cs, ds = h("gdt", 0), h("gdt", 1)
    if cs == 0 or ds == 0 or cs == ds:
        problems.append(f"segment selectors must be non-zero and different (cs={cs:#x}, ds={ds:#x})")
    a, b = h("memory test", 0), h("memory test", 1)
    if a < 0x100000 or b < a or b - a + 1 < 0x10000 or (b + 1) > mem * 1024 * 1024:
        problems.append(f"the memory test range {a:#x}..{b:#x} must lie in RAM above 1 MiB and be at least 64 KiB")
    if h("divide error", 0) < 0x100000:
        problems.append("the divide error must have happened in the kernel (eip >= 1 MiB)")
    cr3 = h("paging on", 0)
    if cr3 & 0xFFF or cr3 == 0:
        problems.append(f"cr3 must be the address of a page-aligned page directory, got {cr3:#x}")
    addr, code = h("page fault", 0), h("page fault", 1)
    if addr < 0x100000 or code & 1:
        problems.append(f"the page fault must be on an address above 1 MiB that was NOT present (error bit 0 = 0): addr={addr:#x} err={code:#x}")
    return problems, text


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    quiet = "--quiet" in sys.argv
    fast = "--fast" in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    kernel = args[0]
    failed = False
    transcripts = []
    for mem in ((64,) if fast else (64, 128)):
        problems, text = check(kernel, mem)
        transcripts.append(text)
        if problems:
            failed = True
            if not quiet:
                for p in problems:
                    print(f"FAIL (-m {mem}): {p}")
        elif not quiet:
            print(f"pass (-m {mem}): {len(SPEC)} lines in order, all values plausible")
    if not failed and not fast:
        problems, text = check(kernel, 64)             # determinism: the same run again prints the same transcript
        if text != transcripts[0]:
            failed = True
            print("FAIL: two runs with the same configuration printed different transcripts")
        elif not quiet:
            print("pass: the transcript is identical on a second run")
    print("FAILED" if failed else "ACCEPTED")
    sys.exit(1 if failed else 0)


main()
