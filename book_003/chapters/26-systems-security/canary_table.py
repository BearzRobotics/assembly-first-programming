#!/usr/bin/env python3
"""canary_table.py: (with address randomization off, so that the result does not depend on luck) feed arguments of growing length to the two builds of canary.c and say how each run ended."""
import ctypes
import resource
import signal
import subprocess

ADDR_NO_RANDOMIZE = 0x0040000


def child_setup():
    """in the child, before exec: no core dump, and address-space randomization off (what `setarch -R` does with personality(2))"""
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    ctypes.CDLL(None).personality(ADDR_NO_RANDOMIZE)


def how(rc):
    return "returned normally" if rc == 0 else f"killed by {signal.Signals(-rc).name}" if rc < 0 else f"exit status {rc}"


print(f"{'argument':>9}  {'without canary':24}with -fstack-protector-all")
for n in (8, 15, 20, 24, 28, 40):
    res = []
    for b in ("canary-off", "canary-on"):
        try:
            p = subprocess.run([f"out/{b}", "A" * n], capture_output=True, text=True, timeout=10, preexec_fn=child_setup)
            res.append(how(p.returncode) + (" (stack smashing detected)" if "stack smashing" in p.stderr else ""))
        except subprocess.TimeoutExpired:
            res.append("did not finish in 10 s")
    print(f"{n:>6} B  {res[0]:24}{res[1]}")
