#!/usr/bin/env python3
"""Parse this process's /proc/self/maps: print the six fields of one line and the permission strings that occur."""
import re
lines = open("/proc/self/maps").read().splitlines()
pat = re.compile(r"^([0-9a-f]+)-([0-9a-f]+) ([r-][w-][x-][ps]) ([0-9a-f]+) ([0-9a-f]+:[0-9a-f]+) (\d+)\s*(.*)$")
ok = all(pat.match(l) for l in lines)
print("every line matches: start-end perms offset dev inode [pathname]:", ok)
print("page-aligned start and end on every line:", all(int(pat.match(l).group(1), 16) % 4096 == 0 and int(pat.match(l).group(2), 16) % 4096 == 0 for l in lines))
