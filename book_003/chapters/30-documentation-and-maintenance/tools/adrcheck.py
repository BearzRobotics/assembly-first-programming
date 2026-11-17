#!/usr/bin/env python3
"""adrcheck.py - check the architecture decision records in a directory (docs/adr).

    python3 -I adrcheck.py DIR

Each record is NNNN-short-title.md, numbers 0001, 0002, ... with no gaps, and has:
  a first line `# ADR NNNN: Title` with the same number as the file name,
  a line `Status: Proposed | Accepted | Deprecated | Superseded by ADR NNNN` (the named record must exist),
  a line `Date: YYYY-MM-DD`,
  the sections `## Context`, `## Decision`, `## Consequences`,
and DIR/README.md lists every record. Exit status 1 on the first group of problems."""
import os
import re
import sys


def main(d):
    names = sorted(f for f in os.listdir(d) if re.match(r"\d{4}-.*\.md$", f))
    problems = []
    nums = [int(n[:4]) for n in names]
    if nums != list(range(1, len(nums) + 1)):
        problems.append(f"numbers are not 0001..{len(nums):04d} without gaps: {nums}")
    index = open(os.path.join(d, "README.md"), encoding="utf-8").read() if os.path.exists(os.path.join(d, "README.md")) else ""
    for n in names:
        text = open(os.path.join(d, n), encoding="utf-8").read()
        if not re.match(rf"# ADR {n[:4]}: \S", text):
            problems.append(f"{n}: first line must be '# ADR {n[:4]}: Title'")
        st = re.search(r"^Status: (Proposed|Accepted|Deprecated|Superseded by ADR (\d{4}))$", text, re.M)
        if not st:
            problems.append(f"{n}: missing or malformed Status line")
        elif st.group(2) and f"{st.group(2)}-" not in " ".join(x[:5] for x in names):
            problems.append(f"{n}: superseded by ADR {st.group(2)}, which does not exist")
        if not re.search(r"^Date: \d{4}-\d{2}-\d{2}$", text, re.M):
            problems.append(f"{n}: missing Date line")
        for sec in ("Context", "Decision", "Consequences"):
            if f"\n## {sec}\n" not in text:
                problems.append(f"{n}: missing section '## {sec}'")
        if n not in index:
            problems.append(f"README.md does not list {n}")
    for p in problems:
        print("adrcheck:", p)
    print(f"adrcheck: {len(names)} records, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
