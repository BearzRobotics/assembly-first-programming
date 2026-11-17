#!/usr/bin/env python3
"""keys.py DISK.img - boot the keyboard kernel, wait for "keys: ready", press and release the key `a` through QEMU's monitor
(`sendkey a`) and print what the kernel wrote. The monitor is a text console on a TCP port (-monitor tcp:...,server,nowait)."""
import os, socket, subprocess, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "17-building-a-bootloader"))
import qemu_boot


def run(disk, port=19621, timeout=90):
    args = qemu_boot.qemu_args(disk, ["-monitor", f"tcp:127.0.0.1:{port},server,nowait"])
    q = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    out = b""
    end = time.time() + timeout
    try:
        os.set_blocking(q.stdout.fileno(), False)
        sent = False
        while time.time() < end and q.poll() is None:
            try:
                chunk = q.stdout.read()
            except BlockingIOError:
                chunk = None
            if chunk:
                out += chunk
            if not sent and b"keys: ready" in out:
                with socket.create_connection(("127.0.0.1", port), timeout=10) as s:
                    s.recv(4096)
                    s.sendall(b"sendkey a\n")
                    time.sleep(1)
                sent = True
            time.sleep(0.05)
        out += q.stdout.read() or b""
    finally:
        if q.poll() is None:
            q.kill()
        q.wait()
    return qemu_boot.exit_code(q.returncode), out.decode().replace("\r\n", "\n")


if __name__ == "__main__":
    code, text = run(sys.argv[1])
    sys.stdout.write(text)
    print(f"[guest exit code {code}]")
