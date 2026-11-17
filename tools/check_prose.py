#!/usr/bin/env python3
"""Tests for the prose: what a chapter says must be what the code does.

Usage:  python3 -I tools/check_prose.py [--book N] [--exercises] [--only-exercises] [--strict-art] [chapter-dir ...]

Book 1 lives at the top level of the repository, Books 2 and 3 in book_002/ and book_003/. Every path below is relative to the
book's own root. Chapter directories may be given as chapters/NN-x (Book 1) or book_002/chapters/NN-x; with --book N and no
directories, every chapter of that book is checked.

With no directories it checks every chapter. Checks:

1. LISTINGS.  A fenced block that follows a line  <!-- listing: FILE -->  or
   <!-- listing: FILE:FIRST-LAST -->  (paths relative to the chapter directory, lines counted
   from 1, inclusive) must be exactly those lines of that file (trailing spaces ignored).
   Code in the text cannot drift from the code in the repository.

2. OUTPUTS.   A fenced block that follows  <!-- run: COMMAND -->  must equal what COMMAND prints
   (stdout, then stderr), run in the chapter directory after `make`.  A first line of the block
   that starts with "$ " is the prompt and is ignored.  Exit status is not checked unless the
   marker is  <!-- run[N]: COMMAND -->  (the status must then be N).

3. NUMBERS.   <!-- expect: COMMAND => TEXT -->  anywhere in the chapter: COMMAND's output must
   contain TEXT *and* TEXT must appear in the chapter's prose.  This pins a quoted number
   ("the table has 4,096 slots") to the program that produced it.

4. DIAGRAMS.  Every ```text block that contains box or arrow characters is checked for width
   (at most 120 columns, or 100 with --strict-art) and for stray tabs.  A chapter that declares the marker
   <!-- diagrams: N -->  must contain at least N diagram blocks (--strict-art: every
   chapter that has the marker, even if it is zero).

5. EXERCISES (--exercises).  Every numbered guided exercise, the independent challenge, and
   the broken program of a chapter must have a solution in exercises/solutions/ (or, for the
   broken program, under debugging/solutions/).  Prints the gaps.

6. LINKS.  Every relative Markdown link in the chapter must point to an existing file.

Exit status 0 only if every check passes.
"""
import os, re, subprocess, sys, glob

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_argv = sys.argv[1:]
_book = None
if "--book" in _argv:
    _i = _argv.index("--book")
    _book = _argv[_i + 1]
    del _argv[_i:_i + 2]
args = [a for a in _argv if not a.startswith("--")]
for _a in args:                                   # book_002/chapters/05-x  ->  book 2, chapters/05-x
    _m = re.match(r"(?:\./)?book_00(\d)/", _a)
    if _m:
        _book = _m.group(1)
args = [re.sub(r"^(?:\./)?book_00\d/", "", a) for a in args]
ROOT = REPO if _book in (None, "1") else os.path.join(REPO, f"book_00{_book}")
if not os.path.isdir(ROOT):
    print(f"{os.path.basename(ROOT)} does not exist yet: nothing to check")
    sys.exit(0)
os.chdir(ROOT)
EXERCISES = "--exercises" in sys.argv
STRICT_ART = "--strict-art" in sys.argv
ONLY_EXERCISES = "--only-exercises" in sys.argv   # skip checks 1-4 and 6: just the exercise-coverage report
EXERCISES = EXERCISES or ONLY_EXERCISES
WIDTH = 100 if STRICT_ART else 120
chapters = args or sorted(glob.glob("chapters/[0-9][0-9]-*"))

fails = 0
checked = {"listing": 0, "run": 0, "expect": 0, "diagram": 0, "link": 0}


def bad(where, msg):
    global fails
    fails += 1
    print(f"FAIL {where}: {msg}")


def fenced_blocks(text):
    """Yield (marker_line_or_None, info, body, line_no) for every fenced block."""
    lines = text.split("\n")
    i = 0
    marker = None
    while i < len(lines):
        ln = lines[i]
        m = re.match(r"^(\s*)```(\S*)\s*$", ln)
        if m:
            info = m.group(2)
            j = i + 1
            body = []
            while j < len(lines) and not re.match(r"^\s*```\s*$", lines[j]):
                body.append(lines[j])
                j += 1
            yield marker, info, "\n".join(body), i + 1
            marker = None
            i = j + 1
            continue
        if ln.strip().startswith("<!--") and ln.strip().endswith("-->"):
            marker = ln.strip()
        elif ln.strip() and not ln.strip().startswith("<!--"):
            marker = None
        i += 1


def norm(s):
    return "\n".join(l.rstrip() for l in s.strip("\n").split("\n"))


built = set()


def build(d):
    if d in built:
        return
    built.add(d)
    if os.path.exists(os.path.join(d, "Makefile")):
        subprocess.run(["make", "-s", "-C", d], capture_output=True)


def run_in(d, cmd):
    # a command that runs a project stage (../../projects/ose-character-manager/chNN-x/...) needs that stage built
    for st in re.findall(r"projects/ose-character-manager/([A-Za-z0-9_-]+)/", cmd):
        stage = os.path.join("projects/ose-character-manager", st)
        if os.path.isdir(stage):
            build(stage)
    p = subprocess.run(cmd, shell=True, cwd=d, capture_output=True, text=True, timeout=120)
    return p.returncode, p.stdout + p.stderr


for d in ([] if ONLY_EXERCISES else chapters):
    readme = os.path.join(d, "README.md")
    if not os.path.exists(readme):
        continue
    text = open(readme, encoding="utf-8").read()
    where0 = os.path.basename(d.rstrip("/"))

    fences = [i + 1 for i, l in enumerate(text.split("\n")) if re.match(r"^\s*```", l)]
    if len(fences) % 2:                                   # an unpaired fence turns prose into code (and hides test markers)
        bad(where0, f"unbalanced code fences ({len(fences)}): the last fence is on line {fences[-1]}")
    for marker, info, body, ln in fenced_blocks(text):
        where = f"{where0}:{ln}"
        if marker:
            m = re.match(r"<!--\s*listing:\s*(\S+?)(?::(\d+)-(\d+))?\s*-->$", marker)
            if m:
                checked["listing"] += 1
                path = os.path.join(d, m.group(1))
                if not os.path.exists(path):
                    bad(where, f"listing file {m.group(1)} does not exist")
                else:
                    src = open(path, encoding="utf-8").read().split("\n")
                    if m.group(2):
                        a, b = int(m.group(2)), int(m.group(3))
                        src = src[a - 1:b]
                    if norm("\n".join(src)) != norm(body):
                        bad(where, f"listing differs from {m.group(1)}" + (f" lines {m.group(2)}-{m.group(3)}" if m.group(2) else ""))
            m = re.match(r"<!--\s*run(?:\[(\d+)\])?:\s*(.+?)\s*-->$", marker)
            if m:
                checked["run"] += 1
                build(d)
                try:
                    rc, out = run_in(d, m.group(2))
                except subprocess.TimeoutExpired:
                    bad(where, f"command timed out: {m.group(2)}")
                    continue
                want = body.split("\n")
                if want and want[0].startswith("$ "):
                    want = want[1:]
                if norm(out) != norm("\n".join(want)):
                    bad(where, f"output of `{m.group(2)}` differs from the text:\n--- text\n{norm(chr(10).join(want))}\n--- actual\n{norm(out)}")
                if m.group(1) is not None and rc != int(m.group(1)):
                    bad(where, f"`{m.group(2)}` exited {rc}, text says {m.group(1)}")

    for m in re.finditer(r"<!--\s*expect:\s*(.+?)\s*=>\s*(.+?)\s*-->", text):
        checked["expect"] += 1
        cmd, want = m.group(1), m.group(2)
        build(d)
        rc, out = run_in(d, cmd)
        prose = re.sub(r"<!--.*?-->", "", text, flags=re.S)
        if want not in out:
            bad(where0, f"`{cmd}` did not print {want!r}")
        if want not in prose:
            bad(where0, f"{want!r} is pinned to `{cmd}` but is not in the prose")

    nblocks = 0
    for marker, info, body, ln in fenced_blocks(text):
        if info == "text" and re.search(r"[+|\\/<>─│┌┐└┘├┤▶◀→←↑↓]|--", body) and "\n" in body:
            if re.search(r"[+\-]{3,}|[│┌└]|\|", body):
                nblocks += 1
                checked["diagram"] += 1
                for k, line in enumerate(body.split("\n")):
                    if len(line) > WIDTH:
                        bad(f"{where0}:{ln + 1 + k}", f"diagram line is {len(line)} columns (max {WIDTH})")
                    if "\t" in line:
                        bad(f"{where0}:{ln + 1 + k}", "tab in a diagram")
    m = re.search(r"<!--\s*diagrams:\s*(\d+)\s*-->", text)
    if m and nblocks < int(m.group(1)):
        bad(where0, f"declares {m.group(1)} diagrams, has {nblocks}")

    for m in re.finditer(r"debugging/(broken|solutions)/(\d\d-[a-z0-9-]+)", text):   # named in the text, not only linked
        checked["link"] += 1
        if not os.path.isdir(f"debugging/{m.group(1)}/{m.group(2)}"):
            bad(where0, f"no directory debugging/{m.group(1)}/{m.group(2)}")
    for m in re.finditer(r"\]\(([^)#\s]+)(?:#[^)]*)?\)", text):
        t = m.group(1)
        if re.match(r"[a-z]+:", t):
            continue
        checked["link"] += 1
        if not os.path.exists(os.path.normpath(os.path.join(d, t))):
            bad(where0, f"broken link {t}")

# --- exercise coverage -------------------------------------------------------------------------
if EXERCISES and not os.path.exists("exercises/solutions/README.md"):
    print("exercise coverage: this book has no exercises/solutions/README.md yet; skipped")
elif EXERCISES:
    sol = open("exercises/solutions/README.md", encoding="utf-8").read()
    rows = {}
    for line in sol.split("\n"):
        m = re.match(r"\|\s*(ch\d\d)\s+(.*?)\s*\|", line)
        if m:
            rows.setdefault(m.group(1), []).append(m.group(2).lower())
    gaps = 0
    for d in chapters:
        readme = os.path.join(d, "README.md")
        if not os.path.exists(readme):
            continue
        n = os.path.basename(d)[:2]
        key = "ch" + n
        text = open(readme, encoding="utf-8").read()
        have = " ".join(rows.get(key, []))
        files = " ".join(os.listdir(f"exercises/solutions/{key}")) if os.path.isdir(f"exercises/solutions/{key}") else ""
        m = re.search(r"##\s+\d+\.\d+\s+Guided exercises\n(.*?)(?=\n##\s)", text, re.S)
        if m:
            nums = sorted({int(x) for x in re.findall(r"(?m)^(\d+)\.\s", m.group(1))})
            for k in nums:
                if not re.search(rf"\bex{k}\b|\bex\d+(?:[-/ ,]+(?:ex)?\d+)*\b[^|]*\b{k}\b", have) and f"ex{k}" not in files:
                    print(f"GAP  {key} guided exercise {k}: no solution row or file")
                    gaps += 1
        if re.search(r"##\s+\d+\.\d+\s+Independent challenge", text) and "challenge" not in have and "challenge" not in files:
            print(f"GAP  {key} independent challenge: no solution")
            gaps += 1
        if re.search(r"##\s+\d+\.\d+\s+Broken program", text) and not re.search(r"There is no broken program", text):
            dirs = glob.glob(f"debugging/broken/{n}-*")
            if not dirs:
                print(f"GAP  {key} broken program: no debugging/broken/{n}-*")
                gaps += 1
            for b in dirs:
                s = b.replace("broken", "solutions")
                if not os.path.isdir(s):
                    print(f"GAP  {key} broken program: no {s}")
                    gaps += 1
    print(f"exercise gaps: {gaps}")
    if gaps:
        fails += 1

print("checked: " + ", ".join(f"{v} {k}s" for k, v in checked.items()))
print("FAIL" if fails else "pass")
sys.exit(1 if fails else 0)
