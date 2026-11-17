#!/usr/bin/env python3
"""Checks (and optionally fills) the tested blocks of Book 3's reference appendices (B onward).

tools/check_prose.py reads a chapter's README.md; an appendix is a single file, so this script stages each appendix as
check/<LETTER>/README.md (relative links rewritten for the deeper directory, `samples` linked in) and runs the prose
check on those directories.  Commands in the markers run with that directory as the working directory.

    python3 -I check_appendices.py            run the checks (builds samples/ first)
    python3 -I check_appendices.py --fill     first rewrite every  <!-- run: CMD -->  block with CMD's real output
"""
import glob, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
CHECK = os.path.join(HERE, "check")
LINK = re.compile(r"(\]\()(?!https?:|#|mailto:)([^)\s]+)")


def staged(path):
    letter = os.path.basename(path)[0]
    d = os.path.join(CHECK, letter)
    os.makedirs(d, exist_ok=True)
    text = open(path, encoding="utf-8").read()
    text = LINK.sub(lambda m: m.group(1) + "../../" + m.group(2), text)
    open(os.path.join(d, "README.md"), "w", encoding="utf-8").write(text)
    link = os.path.join(d, "samples")
    if not os.path.islink(link):
        os.symlink("../../samples", link)
    return d


def fill(path, d):
    lines = open(path, encoding="utf-8").read().split("\n")
    out, i, marker, changed = [], 0, None, 0
    while i < len(lines):
        ln = lines[i]
        if re.match(r"^\s*```", ln) and marker:
            j = i + 1
            while not re.match(r"^\s*```\s*$", lines[j]):
                j += 1
            lm = re.match(r"<!--\s*listing:\s*(\S+?)(?::(\d+)-(\d+))?\s*-->$", marker)
            m = re.match(r"<!--\s*run(?:\[(\d+)\])?:\s*(.*?)\s*-->$", marker)
            if lm:
                src = open(os.path.join(d, lm.group(1)), encoding="utf-8").read().split("\n")
                if src and src[-1] == "":
                    src.pop()
                if lm.group(2):
                    src = src[int(lm.group(2)) - 1:int(lm.group(3))]
                if src != lines[i + 1:j]:
                    changed += 1
                out.append(ln)
                out.extend(src)
                out.append(lines[j])
            elif m:
                p = subprocess.run(m.group(2), shell=True, cwd=d, capture_output=True, text=True, timeout=300)
                body = (p.stdout + p.stderr).rstrip("\n").split("\n")
                old = lines[i + 1:j]
                if old and old[0].startswith("$ "):
                    body = [old[0]] + body
                if body != old:
                    changed += 1
                out.append(ln)
                out.extend(body)
                out.append(lines[j])
            else:
                out.extend(lines[i:j + 1])
            i, marker = j + 1, None
            continue
        if ln.strip().startswith("<!--") and ln.strip().endswith("-->"):
            marker = ln.strip()
        elif ln.strip():
            marker = None
        out.append(ln)
        i += 1
    open(path, "w", encoding="utf-8").write("\n".join(out))
    return changed


def main():
    subprocess.run(["make", "-s", "-C", os.path.join(HERE, "samples")], check=True)
    files = sorted(f for f in glob.glob(os.path.join(HERE, "[B-Z]-*.md")))
    dirs = []
    for f in files:
        d = staged(f)
        if "--fill" in sys.argv:
            n = fill(f, d)
            print(f"filled {os.path.basename(f)}: {n} block(s) changed")
            d = staged(f)
        dirs.append(os.path.relpath(d, os.path.join(REPO, "book_003")))
    r = subprocess.run([sys.executable, "-I", "tools/check_prose.py", "--book", "3"] + ["book_003/" + x for x in dirs], cwd=REPO)
    sys.exit(r.returncode)


main()
