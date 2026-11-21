#!/usr/bin/env python3
"""ex3-callsites.py - every direct call of curl_url_set in the stripped curl, and the function that contains it."""
import os, re, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "10-following-data-through-a-program"))
import curlkey

target = curlkey.by_name("curl_url_set")[0]
dis = subprocess.run(["objdump", "-d", "-j", ".text", "-M", "intel", "--no-show-raw-insn", curlkey.STRIPPED], capture_output=True, text=True).stdout
sites = [int(m.group(1), 16) for m in (re.match(r"\s*([0-9a-f]+):\tcall\s+(?:0x)?%x\b" % target, l) for l in dis.splitlines()) if m]
funcs = sorted({curlkey.func_at(s)[0] for s in sites})
print(f"{len(sites)} direct calls of curl_url_set, in {len(funcs)} functions:")
print("  " + ", ".join(funcs))
