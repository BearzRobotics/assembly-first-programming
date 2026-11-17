#!/usr/bin/env python3
"""make_fixture.py DIR: write a small fake /sys and /proc (the files `sysview` reads) so the chapter's output is the same on every
machine. The layout and the numbers follow the kernel documentation (Documentation/ABI/stable/sysfs-block): `size` is in 512-byte
sectors, `dev` is "major:minor", `queue/rotational` is 1 for spinning disks."""
import os, shutil, sys

root = sys.argv[1]
shutil.rmtree(root, ignore_errors=True)

def w(path, text):
    p = os.path.join(root, path)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(text + "\n")

def disk(name, major, minor, sectors, ro, rm, rota, model, parts, logical=512, physical=512):
    b = f"sys/block/{name}"
    w(f"{b}/dev", f"{major}:{minor}"); w(f"{b}/size", str(sectors)); w(f"{b}/ro", str(ro)); w(f"{b}/removable", str(rm))
    w(f"{b}/queue/rotational", str(rota)); w(f"{b}/queue/logical_block_size", str(logical)); w(f"{b}/queue/physical_block_size", str(physical))
    if model: w(f"{b}/device/model", model)
    w(f"sys/class/block/{name}/uevent", f"MAJOR={major}\nMINOR={minor}\nDEVNAME={name}\nDEVTYPE=disk")
    for i, (psec, start) in enumerate(parts, 1):
        pn = f"{name}p{i}" if name[-1].isdigit() else f"{name}{i}"
        w(f"{b}/{pn}/dev", f"{major}:{minor + i}"); w(f"{b}/{pn}/size", str(psec)); w(f"{b}/{pn}/partition", str(i)); w(f"{b}/{pn}/start", str(start))
        w(f"sys/class/block/{pn}/uevent", f"MAJOR={major}\nMINOR={minor + i}\nDEVNAME={pn}\nDEVTYPE=partition\nPARTN={i}")

disk("vda", 252, 0, 41943040, 0, 0, 1, "QEMU HARDDISK", [(2097152, 2048), (39843840, 2099200)], 512, 4096)
disk("sr0", 11, 0, 2097151, 1, 1, 1, "QEMU DVD-ROM", [], 2048, 2048)
disk("nvme0n1", 259, 0, 1953525168, 0, 0, 0, "Fixture NVMe 1TB", [(1048576, 2048), (1952473600, 1050624)])
for name, mac, state, mtu in [("eth0", "52:54:00:12:34:56", "up", 1500), ("lo", "00:00:00:00:00:00", "unknown", 65536)]:
    w(f"sys/class/net/{name}/address", mac); w(f"sys/class/net/{name}/operstate", state); w(f"sys/class/net/{name}/mtu", str(mtu))
w("sys/devices/system/cpu/online", "0-3")
w("proc/cpuinfo", "\n\n".join(f"processor\t: {i}\nvendor_id\t: GenuineIntel\nmodel name\t: Fixture CPU @ 3.00GHz\ncpu MHz\t\t: 3000.000" for i in range(4)))
w("proc/meminfo", "MemTotal:        8123456 kB\nMemFree:         1000000 kB\nMemAvailable:    6543210 kB\nBuffers:          100000 kB")
