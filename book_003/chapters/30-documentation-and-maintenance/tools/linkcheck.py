#!/usr/bin/env python3
"""linkcheck.py - check the relative links of Markdown files: the file must exist and a `#fragment` must name a heading of it.

    python3 -I linkcheck.py FILE.md...

External links (http:, https:, mailto:) are not fetched here: a test that needs the network is a flaky test (`make check-links` at the
top of the repository does that, on demand). Fragments use GitHub's rule: lower-case, punctuation removed, spaces to hyphens."""
import os
import re
import sys

LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)")


def slug(heading):
    s = re.sub(r"[`*_]", "", heading.strip().lower())
    s = re.sub(r"[^\w\s-]", "", s)
    return re.sub(r"\s", "-", s)


def anchors(path):
    out, fence = set(), False
    for line in open(path, encoding="utf-8"):
        if line.startswith("```"):
            fence = not fence
        if not fence and (m := re.match(r"#{1,6}\s+(.*)", line)):
            out.add(slug(m.group(1)))
    return out


def main(files):
    total, bad = 0, 0
    for f in files:
        text, fence = [], False
        for line in open(f, encoding="utf-8"):
            if line.startswith("```"):
                fence = not fence
            elif not fence:
                text.append(line)
        for target in LINK.findall("".join(text)):
            if re.match(r"[a-z]+:", target):
                continue
            total += 1
            path, _, frag = target.partition("#")
            dest = os.path.normpath(os.path.join(os.path.dirname(f), path)) if path else f
            if not os.path.exists(dest):
                print(f"{f}: broken link {target} (no such file)")
                bad += 1
            elif frag and dest.endswith(".md") and frag not in anchors(dest):
                print(f"{f}: broken link {target} (no such heading)")
                bad += 1
    print(f"linkcheck: {total} relative links in {len(files)} files, {bad} broken")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
