"""qemu_screen.py - run a boot image in QEMU without a window, type keys into it, and read the text screen back.
Used by the tests of Chapter 23. How it works (every piece is a QEMU feature you can use by hand):
  * qemu-system-x86_64 -display none -monitor unix:SOCKET,server,nowait   a PC with no window, controlled through a monitor socket
  * monitor command  sendkey KEY            types a key as if on the keyboard
  * monitor command  pmemsave 0xb8000 4000 FILE   copies the PC's text-mode screen (physical memory at B8000h: 80x25 cells of
    2 bytes, the character then its color) into a file; this is what the BIOS's INT 10h writes into.
Use:   with Machine("boot.bin") as m:  m.type("12\\n"); print(m.screen())"""
import os, socket, subprocess, tempfile, time

KEYS = {"\n": "ret", " ": "spc", "\b": "backspace", "-": "minus"}

class Machine:
    def __init__(self, image, extra=(), machine="qemu-system-x86_64"):
        self.dir = tempfile.mkdtemp()
        self.sock_path = os.path.join(self.dir, "mon.sock")
        self.proc = subprocess.Popen(
            [machine, "-drive", f"format=raw,file={image}", "-snapshot", "-display", "none", "-no-reboot",
             "-monitor", f"unix:{self.sock_path},server,nowait", *extra],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(100):
            if os.path.exists(self.sock_path):
                break
            time.sleep(0.05)
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.connect(self.sock_path)
        self.sock.settimeout(0.5)
        self._drain()
        time.sleep(1.0)                       # let the BIOS finish and our boot sector run

    def _drain(self):
        try:
            while self.sock.recv(65536):
                pass
        except (socket.timeout, OSError):
            pass

    def command(self, text):
        self.sock.sendall((text + "\n").encode())
        time.sleep(0.15)
        self._drain()

    def type(self, text):
        for ch in text:
            self.command("sendkey " + KEYS.get(ch, ch))
        time.sleep(0.3)

    def screen(self):
        out = os.path.join(self.dir, "vga.bin")
        self.command(f"pmemsave 0xb8000 4000 \"{out}\"")
        time.sleep(0.2)
        data = open(out, "rb").read()
        rows = [data[r * 160:(r + 1) * 160:2].decode("latin1").rstrip() for r in range(25)]
        while rows and not rows[-1]:
            rows.pop()
        return rows

    def memory(self, address, length):
        out = os.path.join(self.dir, "mem.bin")
        self.command(f"pmemsave {address:#x} {length} \"{out}\"")
        time.sleep(0.2)
        return open(out, "rb").read()

    def close(self):
        self.proc.terminate()
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()
