#!/usr/bin/env python3
"""kvpcases.py [--server "CMD..."] [CASES.jsonl] - run protocol test cases against a KVP server (Chapter 25's protocol).

A case: {"id", "rules", "send": [[type, payload_hex], ...], "expect": [[type, payload_hex_pattern], ...], "tamper": "checksum"|null,
"seqs": optional list of sequence numbers to send (default 1, 2, 3, ...)}.
The server is started once per case as `CMD PORT` (the Chapter 25 servers serve ONE session and exit), the frames are sent one at a time,
and each reply is compared with the expected (type, payload); `??` in a pattern matches any byte (used for the session id, which the
specification leaves open). The reply's sequence number must equal the request's (rule K9). Default server: the Chapter 25 kvd.
Exit status 1 if any case fails."""
import json
import os
import re
import shlex
import socket
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH24 = os.path.join(HERE, "..", "25-reverse-engineering-network-protocols")
sys.path.insert(0, CH24)
import kvp  # noqa: E402

PORT = [18640]


def read_frame(s):
    head = b""
    while len(head) < 4:
        c = s.recv(4 - len(head))
        if not c:
            raise EOFError("connection closed")
        head += c
    n = struct.unpack(">H", head[2:])[0]
    rest = b""
    while len(rest) < n + 1:
        c = s.recv(n + 1 - len(rest))
        if not c:
            raise EOFError("connection closed")
        rest += c
    return kvp.frames(head + rest)[0]


def matches(pattern, payload):
    pat = pattern.lower()
    got = payload.hex()
    return len(pat) == len(got) and all(p == "?" or p == g for p, g in zip(pat, got))


def run_case(server, case):
    PORT[0] += 1
    port = PORT[0]
    p = subprocess.Popen(server + [str(port)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    try:
        p.stdout.readline()
        s = socket.create_connection(("127.0.0.1", port))
        s.settimeout(5)
        replies = []
        seqs = case.get("seqs") or list(range(1, len(case["send"]) + 1))
        for i, (t, hexpl) in enumerate(case["send"], 1):
            frame = kvp.encode(t, seqs[i - 1], bytes.fromhex(hexpl))
            if case.get("tamper") == "checksum" and i == len(case["send"]):
                frame = frame[:-1] + bytes([(frame[-1] + 1) & 255])
            s.sendall(frame)
            try:
                replies.append(read_frame(s))
            except (EOFError, socket.timeout, ConnectionError):
                replies.append(None)
                break
        s.close()
    finally:
        p.kill()
        p.wait()
    problems = []
    if len(replies) != len(case["expect"]) or None in replies:
        problems.append(f"got {len(replies)} replies, expected {len(case['expect'])}")
    for i, (r, (et, ep)) in enumerate(zip(replies, case["expect"]), 1):
        if r is None:
            continue
        t, seq, payload = r
        want_seq = (case.get("seqs") or list(range(1, len(case["expect"]) + 1)))[i - 1]
        if (t, seq) != (et, want_seq) or not matches(ep, payload):
            problems.append(f"reply {i}: got type {t:#04x} seq {seq} payload {payload.hex()}, expected type {et:#04x} seq {want_seq} payload {ep}")
    return problems


def main(argv):
    server = [os.path.join(CH24, "out", "kvd")]
    path = os.path.join(HERE, "cases", "kvp.jsonl")
    it = iter(argv)
    for a in it:
        if a == "--server":
            server = shlex.split(next(it))
        else:
            path = a
    cases = [json.loads(l) for l in open(path) if l.strip() and not l.startswith("#")]
    bad = 0
    for c in cases:
        pr = run_case(server, c)
        if pr:
            bad += 1
            print(f"FAIL  {c['id']} ({','.join(c['rules'])}): " + "; ".join(pr))
    print(f"kvp: {len(cases) - bad} of {len(cases)} cases pass")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
