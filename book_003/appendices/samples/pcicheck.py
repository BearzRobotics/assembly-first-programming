#!/usr/bin/env python3
"""Decode the first 16 bytes of every PCI function's configuration space (/sys/bus/pci/devices/*/config, readable by
an ordinary user) and compare vendor, device and class with `lspci -n -D`."""
import glob, os, struct, subprocess, sys
mine = {}
for d in sorted(glob.glob("/sys/bus/pci/devices/*")):
    cfg = open(os.path.join(d, "config"), "rb").read(16)
    vendor, device, command, status, rev, prog, sub, cls = struct.unpack("<HHHHBBBB", cfg[:12])
    mine[os.path.basename(d)] = (f"{cls:02x}{sub:02x}", f"{vendor:04x}:{device:04x}")
theirs = {}
for line in subprocess.run(["lspci", "-n", "-D"], capture_output=True, text=True).stdout.splitlines():
    f = line.split()
    theirs[f[0]] = (f[1].rstrip(":"), f[2])
bad = [k for k in mine if mine[k] != theirs.get(k)]
print(f"{len(mine) > 0 and 'devices found' or 'no devices'}; fields at offsets 0, 2 and 10-11 match lspci -n -D for all of them: {not bad and len(mine) == len(theirs)}")
sys.exit(1 if bad else 0)
