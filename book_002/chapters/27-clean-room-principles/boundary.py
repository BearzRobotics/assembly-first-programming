#!/usr/bin/env python3
"""boundary.py FILE - check a project boundary statement (the template is boundary-template.md).

Every heading of the template must be present and must have text under it that is not just the template's placeholder.
It does not judge whether the boundary is a *good* one: it only makes the omissions visible.
Exit status 0 if complete, 1 if not."""
import re
import sys

REQUIRED = ["Subject", "Behaviour in scope", "Behaviour out of scope", "Sources allowed", "Sources forbidden",
            "Roles", "Output and licence", "Legal review"]


def main(argv):
    text = open(argv[0], encoding="utf-8").read()
    parts = re.split(r'(?m)^## ', text)[1:]
    sections = {p.split("\n", 1)[0].strip(): p.split("\n", 1)[1] if "\n" in p else "" for p in parts}
    missing = []
    for h in REQUIRED:
        body = sections.get(h)
        if body is None:
            missing.append(f"missing section: {h}")
        elif not re.sub(r'<!--.*?-->|\bTODO\b|[\s*_>-]', '', body, flags=re.S):
            missing.append(f"empty section: {h}")
        elif "<fill in>" in body:
            missing.append(f"unfilled placeholder in: {h}")
    for m in missing:
        print(m)
    print("boundary: complete" if not missing else f"boundary: {len(missing)} problem(s)")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
