#!/usr/bin/env python3
"""qemu_boot.py - boot a disk image in QEMU with no screen and capture what it writes to the serial port.

Used by the tests of Chapters 16-18. Everything it does is a QEMU option you can use by hand:
  -display none -serial stdio    no window; the guest's COM1 is our standard output
  -device isa-debug-exit         a port (0xF4) the guest writes to in order to end the emulator: exit status (value << 1) | 1
  -drive ...,snapshot=on         writes go to a temporary overlay: the disk image is never changed
  -no-reboot                     a triple fault ends QEMU instead of restarting the guest forever
  -m 64                          64 MiB of RAM, so the BIOS memory map is the same on every run
Use as a command:   python3 -I qemu_boot.py DISK.img [--cmdline TEXT] [--timeout SECONDS] [--decode]
                    python3 -I qemu_boot.py DISK.img --gdb SCRIPT.gdb PORT [--cmdline TEXT]   (frozen start, gdb stub, run SCRIPT)
Use as a module:    from qemu_boot import boot;  status, text = boot("out/disk.img", cmdline="scenario=div0")"""
import os, socket, subprocess, sys, tempfile, time

CMDLINE_LBA = 257                 # the sector mkdisk.py reserves for the kernel command line (Chapter 17)


def accel():
    return ["-accel", "kvm" if os.environ.get("QEMU_ACCEL") == "kvm" else "tcg"]   # tcg by default: KVM adds a memory-map entry (see the chapter)


def exit_code(status):
    """isa-debug-exit turns the byte the guest wrote into (byte << 1) | 1; undo that (None when QEMU ended another way)."""
    return (status - 1) >> 1 if status % 2 == 1 and status > 1 else None


def qemu_args(disk, extra=(), memory=64):
    return ["qemu-system-x86_64", *accel(), "-m", str(memory), "-drive", f"format=raw,file={disk},snapshot=on",
            "-display", "none", "-serial", "stdio", "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04",
            "-no-reboot", *extra]


def with_cmdline(disk, cmdline, tmpdir):
    """A copy of the disk image with a different command line (the last sector of the image)."""
    data = bytearray(open(disk, "rb").read())
    off = CMDLINE_LBA * 512
    data[off:off + 512] = cmdline.encode().ljust(512, b"\0")
    path = os.path.join(tmpdir, "disk.img")
    open(path, "wb").write(data)
    return path


def boot(disk, cmdline=None, timeout=60, extra=(), memory=64):
    """Boot the image; returns (qemu exit status, serial output with CR LF turned into LF).
    A machine that prints nothing within the timeout is started once more (a start-up stall of QEMU on a loaded computer)."""
    with tempfile.TemporaryDirectory(prefix="boot") as tmp:
        img = with_cmdline(disk, cmdline, tmp) if cmdline is not None else disk
        for attempt in (1, 2):
            try:
                p = subprocess.run(qemu_args(img, extra, memory), stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout)
                out, status = p.stdout, p.returncode
            except subprocess.TimeoutExpired as e:
                out, status = e.stdout or b"", -1
            text = out.decode("utf-8", "replace").replace("\r\n", "\n").replace("\r", "")
            if text.strip() or attempt == 2:
                return status, text


def wait_port(port, seconds=30):
    end = time.time() + seconds
    while time.time() < end:
        with socket.socket() as sk:
            if sk.connect_ex(("127.0.0.1", port)) == 0:
                return True
        time.sleep(0.2)
    return False


def gdb(disk, script, port, cmdline=None, timeout=120):
    """Start the machine frozen (-S) with QEMU's gdb stub on `port`, run `gdb -batch -x script`, return gdb's output."""
    with tempfile.TemporaryDirectory(prefix="gdb") as tmp:
        img = with_cmdline(disk, cmdline, tmp) if cmdline is not None else disk
        args = qemu_args(img, ["-S", "-gdb", f"tcp:127.0.0.1:{port}"])
        args[args.index("stdio")] = "file:" + os.path.join(tmp, "serial.txt")
        q = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            if not wait_port(port):
                return "QEMU did not open the gdb port\n"
            g = subprocess.run(["gdb", "-batch", "-nx", "-x", script], capture_output=True, timeout=timeout)
            return (g.stdout + g.stderr).decode("utf-8", "replace")
        finally:
            q.kill()
            q.wait()


if __name__ == "__main__":
    a = sys.argv[1:]
    cmd = a[a.index("--cmdline") + 1] if "--cmdline" in a else None
    tmo = int(a[a.index("--timeout") + 1]) if "--timeout" in a else 60
    if "--gdb" in a:
        i = a.index("--gdb")
        sys.stdout.write(gdb(a[0], a[i + 1], int(a[i + 2]), cmd, tmo))
        sys.exit(0)
    st, txt = boot(a[0], cmd, tmo)
    sys.stdout.write(txt)
    if "--decode" in a:
        print(f"[guest exit code {exit_code(st)}]")
