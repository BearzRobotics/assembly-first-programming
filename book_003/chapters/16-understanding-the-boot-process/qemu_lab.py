#!/usr/bin/env python3
"""qemu_lab.py - the three ways Chapter 16 looks at a machine from outside, headless, using plain QEMU options.

  boot DISK                 run the machine; print what the guest writes to its serial port, then the guest's exit code
  gdb DISK SCRIPT [PORT]    start it frozen (-S) with the gdb stub (-gdb tcp:127.0.0.1:PORT) and run a gdb script on it
  bios DISK [SECONDS]       print the firmware's own debug log (SeaBIOS writes it to I/O port 0x402: -device isa-debugcon)

The options: -display none (no window), -serial stdio (COM1 is our standard output), -device isa-debug-exit,iobase=0xf4
(a port the guest writes to end QEMU: exit status (value << 1) | 1), -drive ...,snapshot=on (the image is never modified),
-no-reboot, -accel tcg (software emulation: the same on every machine, unlike KVM)."""
import os, socket, subprocess, sys, tempfile, time


def base(disk, memory=64):
    return ["qemu-system-x86_64", "-accel", "tcg", "-m", str(memory), "-drive", f"format=raw,file={disk},snapshot=on",
            "-display", "none", "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04", "-no-reboot"]


def clean(raw):
    return raw.decode("utf-8", "replace").replace("\r\n", "\n").replace("\r", "")


def boot(disk, timeout=60):
    p = subprocess.run(base(disk) + ["-serial", "stdio"], stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout)
    return p.returncode, clean(p.stdout)


def exit_code(status):
    return (status - 1) >> 1 if status % 2 == 1 and status > 1 else None


def bios_log(disk, timeout=60):
    """SeaBIOS prints a debug log to port 0x402 when QEMU gives that port a character device. A machine that finds nothing to
    boot never ends by itself: after `timeout` seconds QEMU is stopped and the log so far is returned."""
    with tempfile.TemporaryDirectory(prefix="bios") as tmp:
        log = os.path.join(tmp, "bios.log")
        try:
            subprocess.run(base(disk) + ["-serial", "none", "-chardev", f"file,id=dbg,path={log}", "-device", "isa-debugcon,iobase=0x402,chardev=dbg"],
                           stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            pass
        return clean(open(log, "rb").read())


def wait_port(port, seconds=30):
    end = time.time() + seconds
    while time.time() < end:
        with socket.socket() as s:
            if s.connect_ex(("127.0.0.1", port)) == 0:
                return True
        time.sleep(0.2)
    return False


def gdb(disk, script, port=19501, timeout=120):
    q = subprocess.Popen(base(disk) + ["-serial", "null", "-S", "-gdb", f"tcp:127.0.0.1:{port}"],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        if not wait_port(port):
            return "QEMU did not open the gdb port"
        g = subprocess.run(["gdb", "-batch", "-nx", "-x", script], capture_output=True, timeout=timeout)
        text = clean(g.stdout + g.stderr)
        # gdb warns that the target has no executable when the script does not say `file`: that is not news
        return "".join(l + "\n" for l in text.split("\n") if "No executable has been specified" not in l and "determining executable automatically" not in l).rstrip("\n") + "\n"
    finally:
        q.kill()
        q.wait()


if __name__ == "__main__":
    cmd, a = sys.argv[1], sys.argv[2:]
    if cmd == "boot":
        st, txt = boot(a[0])
        sys.stdout.write(txt)
        print(f"[guest exit code {exit_code(st)}]")
    elif cmd == "gdb":
        sys.stdout.write(gdb(a[0], a[1], int(a[2]) if len(a) > 2 else 19501))
    elif cmd == "bios":
        sys.stdout.write(bios_log(a[0], int(a[1]) if len(a) > 1 else 60))
    else:
        raise SystemExit(__doc__)
