#!/usr/bin/env python3
"""check_ch30.py - re-runs every solution of Chapter 30 and compares with the stated results.
    python3 -I check_ch30.py          (needs the chapter built: make -C book_003/chapters/30-documentation-and-maintenance)"""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "30-documentation-and-maintenance"))
T = os.path.join(CH, "tools")
fails = 0


def run(args, cwd=CH, env=None, timeout=1500):
    e = dict(os.environ, **(env or {}))
    p = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=timeout, env=e)
    return p.returncode, p.stdout + p.stderr


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "\n      " + detail[-500:]))
    fails += not ok


def tool(name, *a, **kw):
    return run([sys.executable, "-I", os.path.join(T, name), *a], **kw)


def tmp():
    return tempfile.TemporaryDirectory(prefix="ch30")


def synccheck_root(d, mutate=None):
    """A root for synccheck.py: the real src and zig-out, a private copy of man/, docs/ and CHANGELOG.md."""
    for n in ("src", "zig-out"):
        os.symlink(os.path.join(CH, n), os.path.join(d, n))
    for n in ("man", "docs"):
        shutil.copytree(os.path.join(CH, n), os.path.join(d, n))
    shutil.copy(os.path.join(CH, "CHANGELOG.md"), d)
    if mutate:
        mutate(d)
    return tool("synccheck.py", env={"TALLY_ROOT": d})


def edit(path, old, new, count=1):
    s = open(path, encoding="utf-8").read()
    assert old in s, (path, old)
    open(path, "w", encoding="utf-8").write(s.replace(old, new, count))


# ex1 -- documentation coverage of the 1.0.0 library
rc, out = tool("doccov.py", "versions/v1.0.0/tally.zig")
check("ex1: v1.0.0 has one undocumented item, total_of (8 of 9, 89%)", rc == 1 and "8 documented (89%)" in out and "total_of" in out, out)
with tmp() as d:
    s = open(os.path.join(CH, "versions/v1.0.0/tally.zig"), encoding="utf-8").read()
    s = s.replace("pub fn total_of", "/// Add up a list of counts: the result of `add` applied to each part in turn, starting from `Counts{}`.\npub fn total_of")
    open(os.path.join(d, "tally.zig"), "w").write(s)
    rc, out = tool("doccov.py", os.path.join(d, "tally.zig"))
    check("ex1: with the comment of ex1-answer.md the coverage is 100%", rc == 0 and "9 items, 9 documented (100%)" in out, out)

# ex2 -- apidiff on the two bad releases
rc, out = tool("apidiff.py", "src", "versions/v1.1.1-bad")
check("ex2: 1.1.1-bad: add changed, tally_count_ex removed, a major change released as a patch",
      rc == 1 and "CHANGED  zig fn add" in out and "REMOVED  symbol tally_count_ex" in out and "needed bump: major; bump made: patch" in out, out)
rc, out = tool("apidiff.py", "versions/v1.0.0", "versions/v1.1.0-wrong")
check("ex2: 1.1.0-wrong: TallyCounts grew, nothing removed, a major change released as a minor",
      rc == 1 and "CHANGED  c-struct TallyCounts" in out and "REMOVED" not in out and "needed bump: major; bump made: minor" in out, out)
rc, out = tool("apidiff.py", "versions/v1.0.0", "src")
check("ex2: 1.0.0 -> 1.1.0 is additions only: a minor release, verdict ok", rc == 0 and "needed bump: minor; bump made: minor" in out and "REMOVED" not in out, out)

# ex3 -- the docs checker must be able to fail
rc, out = synccheck_root(tempfile.mkdtemp(prefix="ch30", dir=tempfile.gettempdir()))
check("ex3: synccheck passes on the real documentation", rc == 0 and out.count("ok ") == 5, out)
with tmp() as d:
    rc, out = synccheck_root(d, lambda r: edit(os.path.join(r, "man/tally.conf.5"), "max_line_warn", "max_warn", count=5))
    check("ex3 control: a man page that renames a config key is rejected", rc == 1 and "FAIL  configuration" in out, out)
with tmp() as d:
    rc, out = synccheck_root(d, lambda r: edit(os.path.join(r, "man/tally.1"), "Print the version and exit.", "Print the version and exit.\n.TP\n\\fB\\-\\-frobnicate\\fR\nDoes nothing."))
    check("ex3 control: a man page that documents an option the tool lacks is rejected", rc == 1 and "FAIL  command line" in out, out)
with tmp() as d:
    rc, out = synccheck_root(d, lambda r: edit(os.path.join(r, "man/tally.1"), ".B 2\nA command line", ".B 3\nA command line"))
    check("ex3 control: a wrong exit status in the man page is rejected", rc == 1 and "FAIL  exit statuses" in out, out)

# ex4 -- decision records
with tmp() as d:
    shutil.copytree(os.path.join(CH, "docs/adr"), os.path.join(d, "adr"))
    shutil.copy(os.path.join(HERE, "ex4-0004-unknown-config-keys-are-errors.md"), os.path.join(d, "adr/0004-unknown-config-keys-are-errors.md"))
    rc, out = tool("adrcheck.py", os.path.join(d, "adr"))
    check("ex4: the new record is not in the index: rejected", rc == 1 and "README.md does not list 0004" in out, out)
    open(os.path.join(d, "adr/README.md"), "a").write("| [0004 Unknown configuration keys are errors](0004-unknown-config-keys-are-errors.md) | Accepted |\n")
    rc, out = tool("adrcheck.py", os.path.join(d, "adr"))
    check("ex4: with its index row: 4 records, 0 problems", rc == 0 and "4 records, 0 problems" in out, out)
    os.remove(os.path.join(d, "adr/0002-no-allocator-no-io-in-the-library.md"))
    rc, out = tool("adrcheck.py", os.path.join(d, "adr"))
    check("ex4 control: a gap in the numbering is rejected", rc == 1 and "without gaps" in out, out)

# ex5 -- examples that rot
with tmp() as d:
    doc = os.path.join(d, "bad.md")
    open(doc, "w").write('<!-- example: rotten -->\n```zig\ntest "x" {\n    _ = tally.count_all("abc");\n}\n```\n')
    rc, out = tool("examples.py", doc)
    check("ex5 control: an example that calls a function that does not exist fails", rc == 1 and "example rotten FAILED" in out, out)
    open(doc, "w").write('<!-- example: fresh -->\n```zig\ntest "x" {\n    try std.testing.expectEqual(@as(u64, 1), tally.count("abc").words);\n}\n```\n')
    rc, out = tool("examples.py", doc)
    check("ex5: the corrected example compiles and passes", rc == 0 and "1 compiled and run, 0 failed" in out, out)
rc, out = tool("examples.py", "docs/user-guide.md")
check("ex5: the three examples of the user guide pass", rc == 0 and "3 compiled and run, 0 failed" in out, out)

# ex6 -- a patch release 1.1.1 made by hand in a private copy, and the same with one place forgotten
def release(d, forget=None):
    for n in ("src", "man", "docs", "tools", "build.zig", "CHANGELOG.md"):
        (shutil.copytree if os.path.isdir(os.path.join(CH, n)) else shutil.copy)(os.path.join(CH, n), os.path.join(d, n))
    edit(os.path.join(d, "CHANGELOG.md"), "## [Unreleased]\n", "## [Unreleased]\n\n## [1.1.1] - 2026-11-20\n\n### Fixed\n- The user guide's example for `Counter` now names `max_line`.\n")
    if forget != "src":
        edit(os.path.join(d, "src/tally.zig"), 'pub const version = "1.1.0"', 'pub const version = "1.1.1"')
    if forget != "man":
        for m in ("man/tally.1", "man/tally.conf.5"):
            edit(os.path.join(d, m), '"tally 1.1.0"', '"tally 1.1.1"')
    rc, out = run(["zig", "build", "--cache-dir", os.path.join(CH, ".zig-cache")], cwd=d)
    return rc, out


with tmp() as d:
    rc, out = release(d)
    rc2, out2 = tool("synccheck.py", env={"TALLY_ROOT": d})
    rc3, out3 = tool("apidiff.py", "src", os.path.join(d, "src"))
    check("ex6: release 1.1.1 by hand: version, man pages, changelog and tool agree; apidiff says a patch is enough",
          rc == 0 and rc2 == 0 and rc3 == 0 and "needed bump: patch; bump made: patch" in out3, out + out2 + out3)
with tmp() as d:
    rc, out = release(d, forget="man")
    rc2, out2 = tool("synccheck.py", env={"TALLY_ROOT": d})
    check("ex6 control: forgetting the man page footers is caught", rc == 0 and rc2 == 1 and "FAIL  version" in out2, out + out2)

# challenge -- document the ring buffer
ring = os.path.join(HERE, "challenge-ringbuf.zig")
rc, out = tool("doccov.py", ring)
check("challenge: the documented ring buffer has 100% coverage (10 items)", rc == 0 and "10 items, 10 documented (100%)" in out, out)
rc, out = tool("doccov.py", "challenge/ringbuf.zig")
check("challenge: the undocumented original has 0%", rc == 1 and "10 items, 0 documented (0%)" in out, out)
rc, out = tool("examples.py", "--module", f"ring={ring}", os.path.join(HERE, "challenge-guide.md"))
check("challenge: both examples of the guide compile and pass against the documented ring", rc == 0 and "2 compiled and run, 0 failed" in out, out)
rc, out = run(["zig", "test", ring, "--cache-dir", os.path.join(CH, ".zig-cache")])
check("challenge: the documented source still compiles (its own file has no tests)", rc == 0, out)
with tmp() as d:
    os.makedirs(os.path.join(d, "adr"))
    shutil.copy(os.path.join(HERE, "challenge-adr-0001.md"), os.path.join(d, "adr/0001-fixed-capacity.md"))
    open(os.path.join(d, "adr/README.md"), "w").write("| [0001](0001-fixed-capacity.md) | Accepted |\n")
    rc, out = tool("adrcheck.py", os.path.join(d, "adr"))
    check("challenge: its decision record passes adrcheck", rc == 0, out)

# documentation exercise -- man-pages(7) section order
p = subprocess.run("man 7 man-pages 2>/dev/null | col -b", shell=True, capture_output=True, text=True).stdout
m = re.search(r"Sections within a manual page(.*?)\n\s*\n\s*\n|Sections within a manual page(.*?)\n\n\s+[A-Z][a-z]", p, re.S)
if "Sections within a manual page" not in p:
    print("skip  doc: man 7 man-pages is not installed (apt install manpages)")
else:
    block = p.split("Sections within a manual page", 1)[1]
    order = [l.strip().split("  ")[0].strip() for l in block.split("\n") if re.match(r"^\s+[A-Z][A-Z ]+(\s{2,}\[.*\])?\s*$", l)]
    order = [re.sub(r"\s{2,}\[.*", "", o).strip() for o in order]
    mine = re.findall(r"^\.SH (.+)$", open(os.path.join(CH, "man/tally.1")).read(), re.M)
    pos = [order.index(s) for s in mine if s in order]
    check(f"doc: man 7 man-pages lists {len(order)} sections; tally.1's {mine} are all known and in that order",
          len(pos) == len(mine) and pos == sorted(pos), f"{order} vs {mine}")
    swapped = ["NAME", "SYNOPSIS", "DESCRIPTION", "EXIT STATUS", "OPTIONS"]
    sp = [order.index(s) for s in swapped]
    check("doc control: the order EXIT STATUS before OPTIONS is not the conventional one", sp != sorted(sp))

# the C ABI demonstration
rc, out = run(["./abi_demo.sh", "good"])
rc2, out2 = run(["./abi_demo.sh", "wrong"])
check("ABI: an old C caller sees an intact canary with 1.1.0 and an overwritten one when TallyCounts itself grew",
      rc == 0 and "canary intact" in out and rc2 == 0 and "canary overwritten" in out2, out + out2)

print("FAILED" if fails else "all checks passed")
sys.exit(1 if fails else 0)
