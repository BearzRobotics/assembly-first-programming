#!/usr/bin/env python3
"""fill_blocks.py - regenerate the pinned blocks of README.md from the code, so that the text cannot drift from the programs.

A pinned block in README.md is a fenced block after one of these comment lines (tools/check_prose.py checks them):

    <!-- region: NAME -->                  (optional; names a region of a library file, see REGIONS below)
    <!-- listing: FILE:FIRST-LAST -->      the block is those lines of FILE
    <!-- run: COMMAND -->                  the block is what COMMAND prints (run in this directory, after `make`)

Run `python3 -I fill_blocks.py` after changing a program, then read the diff of README.md. `make test` fails if you forget.
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
LIB = "../../projects/ose-character-manager/lib/"

# NAME -> (file, first line (a regular expression), last line (a regular expression), whether the last line is included)
REGIONS = {
    "quick_partition": (LIB + "sort_functions.inc", r"^\.Lquick_range_part:", r"SORT_TRACE 3", True),
    "merge_loop": (LIB + "sort_functions.inc", r"^\.Lmerge_two_loop:", r"^\.Lmerge_two_tail:", False),
    "cmp_u32": (LIB + "sort_functions.inc", r"^# cmp_col_u32\(", r"^    ret", True),
    "counting_place": (LIB + "sort_functions.inc", r"^\.Lcounting_argsort_u8_sums:", r"^\.Lcounting_argsort_u8_done:", False),
    "lower_bound": (LIB + "sort_functions.inc", r"^# lower_bound_u32\(", r"^\.Llower_bound_u32_done:", False),
    "bitset_test": (LIB + "bitset_functions.inc", r"^# bitset_test\(", r"^\.Lbitset_test_out:", True),
    "bitset_change": (LIB + "bitset_functions.inc", r"^bitset_change:", r"^\.Lbitset_change_bad:", False),
    "bitset_next": (LIB + "bitset_functions.inc", r"^# bitset_next\(", r"^\.Lbitset_next_none:", False),
    "insert_up": (LIB + "bitset_functions.inc", r"^\.Lbitset_insert_at_up:", r"^\.Lbitset_insert_at_out:", False),
}


def region(name):
    path, first, last, inclusive = REGIONS[name]
    lines = open(path, encoding="utf-8").read().split("\n")
    a = next(i for i, l in enumerate(lines) if re.search(first, l))
    b = next(i for i in range(a + 1, len(lines)) if re.search(last, lines[i]))
    end = b if inclusive else b - 1
    return path, a + 1, end + 1


text = open("README.md", encoding="utf-8").read()
lines = text.split("\n")
out = []
i = 0
region_name = None
changed = 0
while i < len(lines):
    ln = lines[i]
    out.append(ln)
    s = ln.strip()
    m = re.match(r"<!--\s*region:\s*(\w+)\s*-->$", s)
    if m:
        region_name = m.group(1)
        i += 1
        continue
    if re.match(r"<!--\s*(listing|run)", s) and s.endswith("-->"):
        # find the fenced block that follows
        j = i + 1
        while j < len(lines) and not lines[j].lstrip().startswith("```"):
            j += 1
        fence = lines[j]
        k = j + 1
        while not lines[k].lstrip().startswith("```"):
            k += 1
        if s.startswith("<!-- listing"):
            if region_name is None:
                sys.exit(f"README.md line {i + 1}: a listing needs a <!-- region: NAME --> line before it")
            path, a, b = region(region_name)
            out[-1] = f"<!-- listing: {path}:{a}-{b} -->"
            body = open(path, encoding="utf-8").read().split("\n")[a - 1:b]
        else:
            cmd = re.match(r"<!--\s*run(?:\[\d+\])?:\s*(.+?)\s*-->$", s).group(1)
            if "make -s" not in cmd and not os.path.exists("sorts"):
                subprocess.run(["make", "-s"], check=True, stdout=subprocess.DEVNULL)
            p = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=300)
            body = (p.stdout + p.stderr).rstrip("\n").split("\n")
        old = lines[j + 1:k]
        if [x.rstrip() for x in old] != [x.rstrip() for x in body]:
            changed += 1
        out += lines[i + 1:j + 1] + body + [lines[k]]
        i = k + 1
        region_name = None
        continue
    i += 1
open("README.md", "w", encoding="utf-8").write("\n".join(out))
print(f"fill_blocks: {changed} block(s) changed")
