"""qemu_avr.py - run a firmware in QEMU's Arduino Uno machine and talk to its serial port (USART0) through a TCP socket.

    with Avr("hello.bin") as m:
        m.read_until(b"Hello")           # bytes the program sent
        m.send(b"x")                     # bytes it receives

QEMU's AVR machine has timers, the USART and the GPIO registers, but no way to press a button or to watch a pin from the outside, so
only what the program says over the serial port can be tested this way.  Time here is wall-clock time (the machine runs about as
fast as the real board), so tests check ranges, not exact values.  The firmware must be a flat binary (llvm-objcopy -O binary)."""
import socket, subprocess, time, select

class Avr:
    def __init__(self, binfile, port=None):
        self.bin = binfile
        s = socket.socket(); s.bind(("127.0.0.1", 0)); self.port = port or s.getsockname()[1]; s.close()
        self.buf = b""; self.t0 = None; self.stamps = []   # (seconds since the first byte, bytes)

    def __enter__(self):
        self.p = subprocess.Popen(["qemu-system-avr", "-machine", "arduino-uno", "-bios", self.bin, "-display", "none", "-monitor", "none",
                                   "-serial", f"tcp:127.0.0.1:{self.port},server=on,wait=on"], stderr=subprocess.DEVNULL)
        for _ in range(100):
            try:
                self.sock = socket.create_connection(("127.0.0.1", self.port)); break
            except OSError:
                time.sleep(0.05)
        else:
            raise RuntimeError("could not connect to QEMU's serial port")
        self.start = time.time()
        return self

    def __exit__(self, *a):
        self.p.terminate(); self.p.wait(); self.sock.close()

    def read_until(self, text, timeout=5.0):
        """Collect output until `text` has appeared (or the time runs out). Returns everything received so far."""
        end = time.time() + timeout
        while text not in self.buf and time.time() < end:
            r, _, _ = select.select([self.sock], [], [], 0.05)
            if r:
                d = self.sock.recv(4096)
                if not d: break
                now = time.time()
                if self.t0 is None: self.t0 = now
                self.stamps.append((now - self.t0, d)); self.buf += d
        return self.buf

    def send(self, data):
        self.sock.sendall(data)
