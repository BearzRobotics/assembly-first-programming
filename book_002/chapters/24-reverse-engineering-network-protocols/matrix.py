#!/usr/bin/env python3
"""matrix.py - the independent implementations against the originals: every client with every server runs the same script of commands
through the recording proxy. All four logs (and all four client outputs) must be identical, byte for byte."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CMDS = ["set color blue", "set shape round", "get color", "get nope", "list", "del color", "del color", "set big " + "x" * 65,
        "set shape square", "list", "raw"]
SERVERS = {"kvd (C)": "./out/kvd", "kvpserver.py": "python3 kvpserver.py"}
CLIENTS = {"kvc (C)": "./out/kvc", "kvpclient.py": "python3 kvpclient.py"}
logs, outs = {}, {}
for sn, sc in SERVERS.items():
    for cn, cc in CLIENTS.items():
        log = f"out/demo/matrix-{len(logs)}.log"
        p = subprocess.run(["./kvsession.sh", sc, cc, log] + CMDS, cwd=HERE, capture_output=True, text=True, timeout=60)
        logs[(cn, sn)] = open(os.path.join(HERE, log)).read()
        outs[(cn, sn)] = p.stdout
ref = next(iter(logs))
ok = True
for key in logs:
    same = logs[key] == logs[ref] and outs[key] == outs[ref]
    ok &= same
    print(f"{key[0]:<13} -> {key[1]:<13} {len(logs[key].splitlines())} messages, {sum(len(l) for l in logs[key].splitlines())} log bytes: "
          + ("same bytes as the first" if same else "DIFFERENT"))
sys.exit(0 if ok else 1)
