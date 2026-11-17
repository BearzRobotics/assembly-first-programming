#!/usr/bin/env python3
"""fuzz_input.py PROGRAM [ROUNDS] - audit: no input may make the program crash, hang, or exit with a status it does not document.
Each round builds a random session out of valid commands and hostile lines (very long lines, NUL bytes, bytes above 127,
carriage returns, huge and negative numbers, odd file names, no final newline) and feeds it to the program on standard input.
Pass criteria: exit status 0 within 30 seconds (a debug build: and no invariant failure, which would be status 70).
The seed of round i is fixed, so a failure can be replayed: the failing input is written to fuzz_fail_<i>.in."""
import os, random, subprocess, sys, tempfile
prog = sys.argv[1]; rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 600
work = tempfile.mkdtemp()
cmds = [b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', b'r', b'u', b's', b'l', b'q', b'Q', b'x', b'']
def junk(r):
    k = r.choice(['num', 'word', 'long', 'nul', 'high', 'crlf', 'neg', 'big', 'path'])
    if k == 'num': return str(r.randint(-5, 40)).encode()
    if k == 'word': return bytes(r.choice(b'abcXYZ _-') for _ in range(r.randint(1, 40)))
    if k == 'long': return b'A' * r.choice([31, 32, 33, 63, 64, 65, 255, 256, 257, 5000])
    if k == 'nul': return b'ab\0cd'
    if k == 'high': return bytes(r.randint(128, 255) for _ in range(r.randint(1, 10)))
    if k == 'crlf': return b'12\r'
    if k == 'neg': return b'-1'
    if k == 'big': return b'99999999999999999999'
    return r.choice([os.path.join(work, 'save.txt').encode(), b'/nonexistent/dir/x', b'/tmp', b'/dev/null', b'/etc/passwd', b'/dev/zero'])
bad = 0
for i in range(rounds):
    r = random.Random(7000 + i)
    lines = [r.choice(cmds) if r.random() < 0.5 else junk(r) for _ in range(r.randint(1, 60))]
    data = b'\n'.join(lines) + (b'\n' if r.random() < 0.8 else b'')
    try:
        p = subprocess.run([prog], input=data, capture_output=True, timeout=30)
        status = p.returncode
    except subprocess.TimeoutExpired:
        status = 'HANG'
    if status != 0:
        bad += 1
        open(f'fuzz_fail_{i}.in', 'wb').write(data)
        print(f'FAIL  round {i}: {status}  (input saved as fuzz_fail_{i}.in)')
print(f'{"pass " if not bad else "FAIL "} {rounds - bad}/{rounds} hostile sessions ended with status 0, no hang')
sys.exit(1 if bad else 0)
