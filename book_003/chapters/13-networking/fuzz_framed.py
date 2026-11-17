#!/usr/bin/env python3
"""Random LPQ sessions through the Zig framed server against a Python model of the protocol (frame.zig's header comment).
Sessions are cut into random chunks, run several at a time (the server is a single epoll loop), and one session pipelines
enough frames that the server's reply buffer fills (back-pressure). Port 19504."""
import os, random, select, socket, struct, subprocess, sys, time

PORT = 19504
SERVER = os.path.join("zig-out", "bin", "framed")


def model(frames):
    out = []
    for k, f in enumerate(frames, 1):
        if not f:
            out.append((1, b"empty frame")); continue
        cmd, arg = f[:1], f[1:]
        if cmd == b"E": out.append((0, arg))
        elif cmd == b"U": out.append((0, arg.upper()))
        elif cmd == b"S": out.append((0, struct.pack(">I", sum(arg) & 0xFFFFFFFF)))
        elif cmd == b"C": out.append((0, struct.pack(">I", k + (1 if os.environ.get("FUZZ_BREAK") else 0))))   # FUZZ_BREAK: a deliberately wrong model: the test must fail
        else: out.append((1, b"unknown command"))
    return out


def encode(frames):
    return b"".join(struct.pack(">H", len(f)) + f for f in frames)


def decode(buf):
    out, i = [], 0
    while i + 2 <= len(buf):
        n = struct.unpack(">H", buf[i:i + 2])[0]
        if i + 2 + n > len(buf): break
        out.append((buf[i + 2], buf[i + 3:i + 2 + n])); i += 2 + n
    return out, buf[i:]


def random_frames(rng, n, maxlen):
    frames = []
    for _ in range(n):
        cmd = rng.choice(b"EEUSCZ?")
        arg = bytes(rng.randrange(256) for _ in range(rng.randrange(0, maxlen)))
        frames.append(bytes([cmd]) + arg if rng.random() > 0.05 else b"")
    return frames


def run(sessions, seed_note):
    """sessions: list of (frames, chunk_sizes_rng). Runs them all concurrently; returns failures."""
    socks, state = [], []
    for frames, rng in sessions:
        s = socket.create_connection(("127.0.0.1", PORT)); s.setblocking(False)
        socks.append(s)
        state.append({"data": encode(frames), "sent": 0, "rx": b"", "want": len(frames), "frames": frames, "rng": rng})
    deadline = time.time() + 60
    while any(len(decode(st["rx"])[0]) < st["want"] for st in state):
        if time.time() > deadline: return [f"{seed_note}: timeout"]
        wr = [s for s, st in zip(socks, state) if st["sent"] < len(st["data"])]
        rd = [s for s, st in zip(socks, state) if len(decode(st["rx"])[0]) < st["want"]]
        r, w, _ = select.select(rd, wr, [], 1)
        for s, st in zip(socks, state):
            if s in w:
                n = st["rng"].choice([1, 2, 3, 7, 50, 500, 4000])
                try: st["sent"] += s.send(st["data"][st["sent"]:st["sent"] + n])
                except BlockingIOError: pass
            if s in r:
                try:
                    chunk = s.recv(65536)
                    if not chunk: st["want"] = -1 if len(decode(st["rx"])[0]) < st["want"] else st["want"]; break
                    st["rx"] += chunk
                except BlockingIOError: pass
    bad = []
    for i, st in enumerate(state):
        got, rest = decode(st["rx"])
        if got != model(st["frames"]) or rest: bad.append(f"{seed_note}: session {i} differs")
    for s in socks: s.close()
    return bad


def main():
    srv = subprocess.Popen([SERVER, str(PORT)], stdout=subprocess.PIPE, text=True)
    srv.stdout.readline()
    bad, rng = [], random.Random(2025)
    try:
        for rnd in range(25):                                   # 25 rounds of 8 concurrent random sessions
            sess = [(random_frames(rng, rng.randrange(1, 30), 300), random.Random(rng.random())) for _ in range(8)]
            bad += run(sess, f"round {rnd}")
        big = [(b"E" + bytes([i % 251]) * 1000) for i in range(600)]   # 600 KB of replies to a client that sends first
        bad += run([(big, random.Random(1))], "pipelined")
        # the oversize length closes the connection after one error frame
        s = socket.create_connection(("127.0.0.1", PORT)); s.sendall(b"\x04\x01"); data = b""
        while True:
            c = s.recv(100)
            if not c: break
            data += c
        if data != b"\x00\x10\x01frame too large": bad.append(f"oversize: {data!r}")
    finally:
        srv.terminate(); srv.wait()
    for b in bad: print("FAIL", b)
    print("fuzz_framed: 200 random sessions + 1 pipelined + oversize:", "FAIL" if bad else "pass")
    return 1 if bad else 0


sys.exit(main())
