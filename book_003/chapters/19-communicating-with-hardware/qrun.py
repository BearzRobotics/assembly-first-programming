#!/usr/bin/env python3
"""qrun.py - run one of this chapter's guests under QEMU, headless, and print what it wrote to its serial port.

    python3 qrun.py ports              run zig-out/bin/ports.elf, print the serial output, check QEMU's exit status
    python3 qrun.py pci --info-pci     also ask QEMU's monitor what is on the PCI bus and print that list (vendor:device)
    python3 qrun.py edu --raw          print the serial output only (no status line)

The guests end by writing to the isa-debug-exit device: QEMU exits with status (code << 1) | 1, so a guest that exits with code 0 makes
QEMU exit with status 1.  The `pci` guest stays alive instead, so that the monitor can be asked.  Everything runs on the TCG
emulator with a fixed CPU model, so the output does not depend on this machine's processor."""
import os, re, socket, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
DEVICES = {                       # extra -device options per guest
    "ports": [],
    "pci": ["-device", "edu", "-device", "pci-testdev,membar=0x100000", "-device", "virtio-rng-pci"],
    "edu": ["-device", "edu"],
    "edu_sse": ["-device", "edu"],
}
BASE = ["qemu-system-x86_64", "-accel", "tcg", "-machine", "pc", "-cpu", "qemu64", "-m", "64", "-nodefaults", "-display", "none",
        "-no-reboot", "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04"]


def command(guest, serial, extra=(), devices=None):
    elf = os.path.join(HERE, "zig-out", "bin", guest + ".elf")
    return BASE + ["-kernel", elf, "-serial", serial] + (DEVICES.get(guest, []) if devices is None else list(devices)) + list(extra)


def run(guest, timeout=60, extra=(), devices=None):
    """Run a guest that exits by itself. Returns (serial output, qemu exit status)."""
    p = subprocess.run(command(guest, "stdio", extra, devices), capture_output=True, timeout=timeout)
    return p.stdout.decode(errors="replace").replace("\r\n", "\n"), p.returncode


def monitor_info_pci(guest, wait_for, timeout=60):
    """Start a guest that stays alive, wait for `wait_for` on the serial port, ask the monitor `info pci`, quit.
    Returns (serial output, list of 'vendor:device' strings from the monitor)."""
    sock_path = tempfile.mktemp(prefix="qmon", dir="/tmp")
    out_path = tempfile.mktemp(prefix="qser", dir="/tmp")
    p = subprocess.Popen(command(guest, "file:" + out_path, ["-monitor", f"unix:{sock_path},server=on,wait=off"]),
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        end = time.time() + timeout
        text = ""
        while time.time() < end:
            if os.path.exists(out_path):
                text = open(out_path, errors="replace").read().replace("\r\n", "\n")
                if wait_for in text:
                    break
            time.sleep(0.1)
        else:
            raise SystemExit(f"timeout: {wait_for!r} never appeared; got {text!r}")
        s = socket.socket(socket.AF_UNIX)
        for _ in range(100):
            try:
                s.connect(sock_path); break
            except OSError:
                time.sleep(0.05)
        s.settimeout(5)
        s.recv(4096)                                  # the banner
        s.sendall(b"info pci\n")
        data = b""
        end = time.time() + 10
        while time.time() < end and not data.rstrip().endswith(b"(qemu)") or b"Bus" not in data:
            try:
                data += s.recv(65536)
            except socket.timeout:
                break
        s.sendall(b"quit\n")
        ids = re.findall(r"PCI device ([0-9a-f]{4}):([0-9a-f]{4})", data.decode(errors="replace"))
        return text, [f"{v}:{d}" for v, d in ids]
    finally:
        p.kill(); p.wait()
        for f in (sock_path, out_path):
            if os.path.exists(f): os.unlink(f)


if __name__ == "__main__":
    guest = sys.argv[1]
    if "--info-pci" in sys.argv:
        text, ids = monitor_info_pci(guest, "guest pci: done")
        print(text, end="")
        print("QEMU's monitor (info pci):")
        for i in ids: print("  " + i)
    else:
        text, status = run(guest)
        print(text, end="")
        if "--raw" not in sys.argv:
            if status % 2:
                print(f"[qemu exit status {status}: the guest left through the exit device with code {(status - 1) // 2}]")
            else:
                print(f"[qemu exit status {status}: the guest never reached the exit device: it crashed, or QEMU stopped]")
