#!/usr/bin/env python3
"""qemu_uefi.py - run a UEFI application in QEMU with OVMF firmware, type into it, and capture what it prints.
Used by the tests of Chapter 28. How it works (every piece is a QEMU feature you can use by hand):
  * the application is copied to  esp/EFI/BOOT/BOOTX64.EFI  in a temporary directory: the path the firmware looks for on a disk that
    has no boot entry. QEMU's  -drive file=fat:rw:esp,format=raw  presents that directory to the guest as a FAT disk (no mkfs, no mount; 'rw' is what lets a read-write drive attach: QEMU's manual calls writing to such a disk experimental, and our programs only read it);
  * the firmware is OVMF: its code (read only) and a private copy of its variable store are given as two pflash drives;
  * -display none -serial stdio: the firmware's text console is the serial port, so what the program prints arrives on our
    standard input, and what we write is what its ConIn reads: no screen to read back, unlike Chapter 27;
  * a program that ends by calling ResetSystem(shutdown) makes QEMU exit by itself; one that simply returns lets the firmware try
    its next boot entry (it prints 'BdsDxe: loading ...' again), which is how we know it is finished.
Use as a command:   python3 -I qemu_uefi.py PROGRAM.efi ['WAIT::KEYS' ...]
     each 'WAIT::KEYS' waits until the program has printed WAIT, then types KEYS (Python escapes: \\r is Enter, \\x7f is Backspace).
Use as a module:    from qemu_uefi import run;  text = run("info.efi", [("Press any key", " ")])"""
import os, re, shutil, subprocess, sys, tempfile, threading, time

CODE = "/usr/share/OVMF/OVMF_CODE_4M.fd"
VARS = "/usr/share/OVMF/OVMF_VARS_4M.fd"
last_raw = b""                       # the unprocessed bytes of the last run (the tests look for colour codes in it)
CSI = re.compile(r"\x1b\[[0-9;?=]*[A-Za-z]")


def accel():
    return ["-enable-kvm"] if os.access("/dev/kvm", os.R_OK | os.W_OK) else ["-accel", "tcg"]


def clean(raw):
    """The program's own output: the terminal control sequences removed, CR LF turned into LF, and everything the firmware
    printed before it started the program (the Bds lines) cut away."""
    text = CSI.sub("", raw.decode("utf-8", "replace")).replace("\r\n", "\n").replace("\r", "")
    m = re.search(r"BdsDxe: starting [^\n]*\n", text)
    if m:
        text = text[m.end():]
    text = text.split("\nqemu-system")[0]
    return re.split(r"BdsDxe: loading ", text)[0]          # a program that returns lets the firmware go on to its next boot entry


def run(efi, steps=(), timeout=45, memory=256, files=None, extra=()):
    """Run the application; steps is a list of (text to wait for, keys to type). Returns the cleaned output.
    A machine that prints nothing at all within the timeout is started once more (a rare start-up stall of QEMU on a loaded
    computer); a program that prints something and then hangs is not retried: that is a result."""
    out = _run_once(efi, steps, timeout, memory, files, extra)
    if not out.strip():
        out = _run_once(efi, steps, timeout, memory, files, extra)
    return out


def _run_once(efi, steps, timeout, memory, files, extra):
    tmp = tempfile.mkdtemp(prefix="uefi")
    try:
        boot = os.path.join(tmp, "esp", "EFI", "BOOT")
        os.makedirs(boot)
        shutil.copy(efi, os.path.join(boot, "BOOTX64.EFI"))
        for name, data in (files or {}).items():
            with open(os.path.join(tmp, "esp", name), "wb") as f:
                f.write(data)
        shutil.copy(VARS, os.path.join(tmp, "vars.fd"))
        cmd = ["qemu-system-x86_64", "-machine", "q35", *accel(), "-m", str(memory),
               "-drive", f"if=pflash,format=raw,readonly=on,file={CODE}",
               "-drive", f"if=pflash,format=raw,file={os.path.join(tmp, 'vars.fd')}",
               "-drive", f"file=fat:rw:{os.path.join(tmp, 'esp')},format=raw",
               "-display", "none", "-serial", "stdio", "-monitor", "none", "-net", "none", "-no-reboot", *extra]
        p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        buf = bytearray()

        def reader():
            while True:
                b = os.read(p.stdout.fileno(), 4096)
                if not b:
                    return
                buf.extend(b)
        t = threading.Thread(target=reader, daemon=True)
        t.start()
        end = time.time() + timeout
        pos = 0                                    # steps look only at output printed after the previous step
        for wait, keys in steps:
            while wait not in clean(bytes(buf))[pos:]:
                if time.time() > end or p.poll() is not None:
                    break
                time.sleep(0.05)
            else:
                pos = len(clean(bytes(buf)))
                time.sleep(0.2)
                for ch in keys:
                    p.stdin.write(ch.encode())
                    p.stdin.flush()
                    time.sleep(0.05)
        while p.poll() is None and time.time() < end:
            if buf.count(b"BdsDxe: loading ") >= 2:       # the program returned and the firmware moved on: nothing more will come
                break
            if b"Find image based on IP" in buf:          # the last line of the firmware's exception report: the machine is stopped
                time.sleep(0.5)
                break
            time.sleep(0.05)
        if p.poll() is None:
            p.kill()
        p.wait()
        t.join(timeout=2)
        global last_raw
        last_raw = bytes(buf)
        return clean(bytes(buf))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    steps = []
    for a in sys.argv[2:]:
        w, k = a.split("::", 1)
        steps.append((w, k.encode().decode("unicode_escape")))
    sys.stdout.write(run(sys.argv[1], steps))
