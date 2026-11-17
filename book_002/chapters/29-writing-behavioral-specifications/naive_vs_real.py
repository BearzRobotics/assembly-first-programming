#!/usr/bin/env python3
"""naive_vs_real.py - the FIRST draft of rule R3 (Chapter 28's specification v0: "if ARG consists only of decimal digits, VALUE is ARG followed
by a minus sign") against what the real tool sends, for arguments chosen to test it. Prints one line per argument, `ok` or `DIFFERS`."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import speccheck  # noqa: E402


def naive(arg):
    return arg + "-" if arg.isdigit() and arg.isascii() else arg


rec = speccheck.Recorder()
curl = [os.path.realpath(speccheck.DEFAULT_CURL)]
print(f"{'ARG':<22} {'draft v0 says':<24} {'the tool sends':<24}")
for arg in ["5", "0", "007", "5abc", "12 34", "1.5-3", "5-", "9223372036854775807", "9223372036854775808", "abc"]:
    got = speccheck.observe_http(curl, ["-r", arg], rec)["range_headers"][0].split("bytes=", 1)[1]
    want = naive(arg)
    print(f"{arg:<22} {want:<24} {got:<24} {'ok' if got == want else 'DIFFERS'}")
