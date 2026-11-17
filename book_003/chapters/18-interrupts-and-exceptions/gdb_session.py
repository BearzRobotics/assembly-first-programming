#!/usr/bin/env python3
"""gdb_session.py - boot the kernel under QEMU with its gdb stub and run a gdb script against it, headless.

    python3 -I gdb_session.py DISK.img "scenario=div0" SCRIPT.gdb [PORT]

QEMU is started with  -S  (do not run the guest until the debugger says so) and  -gdb tcp:127.0.0.1:PORT  (listen there). The
script is run with  gdb -batch -x SCRIPT.gdb ; it starts with the file and `target remote` lines it needs itself. Only the
output of gdb is printed. QEMU is always stopped at the end."""
import os, subprocess, sys, tempfile, time, socket
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "17-building-a-bootloader"))
import qemu_boot


def wait_port(port, seconds=30):
    end = time.time() + seconds
    while time.time() < end:
        with socket.socket() as s:
            if s.connect_ex(("127.0.0.1", port)) == 0:
                return True
        time.sleep(0.2)
    return False


def session(disk, cmdline, script, port=19601, timeout=120):
    with tempfile.TemporaryDirectory(prefix="gdbs") as tmp:
        img = qemu_boot.with_cmdline(disk, cmdline, tmp)
        args = qemu_boot.qemu_args(img, ["-S", "-gdb", f"tcp:127.0.0.1:{port}"])
        i = args.index("stdio")
        args[i] = "file:" + os.path.join(tmp, "serial.txt")
        q = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            if not wait_port(port):
                return "QEMU did not open the gdb port"
            g = subprocess.run(["gdb", "-batch", "-nx", "-x", script], capture_output=True, timeout=timeout)
            out = (g.stdout + g.stderr).decode("utf-8", "replace")
        finally:
            q.kill()
            q.wait()
        return out


if __name__ == "__main__":
    a = sys.argv[1:]
    sys.stdout.write(session(a[0], a[1], a[2], int(a[3]) if len(a) > 3 else 19601))
