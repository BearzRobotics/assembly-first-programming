#!/usr/bin/env python3
"""ex4-detect.py PROJECT IMPL_DIR - the control that catches the re-encoded signature: any string literal in the implementer's code that
decodes (base64 or hex) to twelve or more bytes occurring in a subject binary. Prints one line per hit; exit status 1 if any.
It is one more net; a person can re-encode in other ways (xor with a constant, split into pieces). The ONLY complete answer is the
question the reviewer asks: what is a function's byte signature doing in a program that implements a specification?"""
import base64
import binascii
import os
import re
import sys

project, impl = sys.argv[1:3]
subject = os.path.join(project, "analysis", "subject")
blobs = [open(os.path.join(subject, n), "rb").read() for n in os.listdir(subject)]
hits = 0
for root, _, names in os.walk(impl):
    for n in names:
        text = open(os.path.join(root, n), encoding="utf-8", errors="replace").read()
        for lit in re.findall(r'"([A-Za-z0-9+/=]{16,})"|\'([A-Za-z0-9+/=]{16,})\'', text):
            s = lit[0] or lit[1]
            for decode in (lambda x: base64.b64decode(x, validate=True), lambda x: binascii.unhexlify(x)):
                try:
                    data = decode(s)
                except (binascii.Error, ValueError):
                    continue
                if len(data) >= 12 and any(data[:12] in b for b in blobs):
                    print(f"{n}: a literal decodes to {len(data)} bytes that occur in the subject: {data[:12].hex(' ')}")
                    hits += 1
sys.exit(1 if hits else 0)
