# check_load.py - every way a save file can be wrong, and a few ways it can be unusual but right.
# For each case this writes a file, runs  ./character  with the input  l / FILE / 8 / q , and checks that
#   * (Chapter 17) after the load the command x must say the name index is consistent, and count one entry per character: a
#     bad file leaves the old index as it was, a good file replaces it;
#   * a bad file gives the expected "Line N: reason" (or the file-level message) and CHANGES NOTHING (the party
#     listed afterwards is still the starting party), and
#   * a good file is loaded and listed.
# Usage: python3 -I tests/check_load.py          (run from the project directory; exits 1 on the first failure)
import os, subprocess, sys, tempfile

HEAD = "format=1\n"
def char(**over):
    f = dict(name="Test Person", **{"class": "Fighter"}, level="2", xp="0", hp="8", hp_max="8",
             str="10", int="11", wis="12", dex="13", con="14", cha="15")
    f.update(over)
    return "[character]\n" + "".join(f"{k}={v}\n" for k, v in f.items())

def without(key):
    return "".join(l for l in char().splitlines(True) if not l.startswith(key + "="))

START = ["1. Brannoc Thistledown (level 1)  <- current", "2. Isolde Verrane (level 2)",
         "3. Pip Underbough (level 1)", "4. Zenobar the Grey (level 3)"]

# (name, file contents, expected line number or None, expected text in the message)
BAD = [
    ("empty file", b"", None, "empty or has only comments"),
    ("only comments", b"# nothing here\n\n# still nothing\n", None, "empty or has only comments"),
    ("no format line", (char()).encode(), 1, "must be format=1"),
    ("format 2", b"format=2\n", 1, "must be format=1"),
    ("CRLF line ends", b"format=1\r\n", 1, "must be format=1"),
    ("line without =", (HEAD + "this has no equals sign\n").encode(), 2, "expected key=value"),
    ("empty key", (HEAD + "=5\n").encode(), 2, "expected key=value"),
    ("unknown key", (HEAD + char() + "speed=9\n").encode(), 15, "unknown key"),
    ("key given twice", (HEAD + char() + "level=3\n").encode(), 15, "given twice"),
    ("format twice", (HEAD + "format=1\n").encode(), 2, "given twice"),
    ("level 15", (HEAD + char(level="15")).encode(), 5, "allowed range"),
    ("level 0", (HEAD + char(level="0")).encode(), 5, "allowed range"),
    ("score 2", (HEAD + char(str="2")).encode(), 9, "allowed range"),
    ("score 19", (HEAD + char(cha="19")).encode(), 14, "allowed range"),
    ("score not a number", (HEAD + char(wis="abc")).encode(), 11, "allowed range"),
    ("score with space", (HEAD + char(dex="1 3")).encode(), 12, "allowed range"),
    ("negative xp", (HEAD + char(xp="-5")).encode(), 6, "allowed range"),
    ("xp too large", (HEAD + char(xp="4294967296")).encode(), 6, "allowed range"),
    ("hp_max 0", (HEAD + char(hp_max="0", hp="0")).encode(), 8, "allowed range"),
    ("hp_max 65536", (HEAD + char(hp_max="65536")).encode(), 8, "allowed range"),
    ("hp above hp_max", (HEAD + char(hp="9")).encode(), None, "hp is larger"),
    ("empty name", (HEAD + char(name="")).encode(), 3, "name is 1 to 32"),
    ("name of 33 characters", (HEAD + char(name="x" * 33)).encode(), 3, "name is 1 to 32"),
    ("tab in name", (HEAD + char(name="a\tb")).encode(), 3, "name is 1 to 32"),
    ("non-ASCII name", (HEAD + char(name="café")).encode(), 3, "name is 1 to 32"),
    ("lower-case class", (HEAD + char(**{"class": "fighter"})).encode(), 4, "unknown class"),
    ("class Wizard", (HEAD + char(**{"class": "Wizard"})).encode(), 4, "unknown class"),
    ("character key before a section", (HEAD + "name=X\n").encode(), 2, "before the first [character]"),
    ("missing key", (HEAD + without("cha")).encode(), None, "missing a key"),
    ("second character missing a key", (HEAD + char() + "\n" + without("xp")).encode(), None, "missing a key"),
    ("current too big", (HEAD + "current=2\n" + char()).encode(), None, "not a character in the file"),
    ("current not a number", (HEAD + "current=x\n" + char()).encode(), 2, "allowed range"),
    ("current after a character", (HEAD + char() + "current=0\n").encode(), 15, "must come before"),
    ("current twice", (HEAD + "current=0\ncurrent=0\n" + char()).encode(), 3, "given twice"),
    ("unknown section", (HEAD + "[monster]\n").encode(), 2, "unknown section"),
    ("[character] before format", b"[character]\nformat=1\n", 1, "must be format=1"),
    ("current with an empty party", b"format=1\ncurrent=1\n", None, "not a character in the file"),
]

GOOD = [
    ("keys in another order, comments, blank lines",
     "# a comment\n\nformat=1\n\ncurrent=1\n# next\n[character]\ncha=15\ncon=14\ndex=13\nwis=12\nint=11\nstr=10\nhp_max=8\nhp=3\n"
     "xp=77\nlevel=2\nclass=Magic-User\nname=  Spaces = and = signs  \n\n[character]\nname=Second\nclass=Thief\nlevel=14\nxp=4294967295\n"
     "hp=65535\nhp_max=65535\nstr=3\nint=18\nwis=3\ndex=18\ncon=3\ncha=18\n",
     ["1. ", "2. "], 2),
    ("empty party", "format=1\ncurrent=0\n", [], 0),
    ("no current line (defaults to 0)", "format=1\n" + char(name="Solo"), ["1. Solo (level 2)  <- current"], 1),
    ("no newline at the end", ("format=1\n" + char(name="NoEol")).rstrip("\n"), ["1. NoEol (level 2)  <- current"], 1),
]

def run(path):
    p = subprocess.run(["./character"], input=f"l\n{path}\n8\nx\nq\n", capture_output=True, text=True, timeout=20)
    return p.stdout

def listing(out):
    return [l.split("> ")[-1] for l in out.splitlines() if l[:3].lstrip("> ")[:2].rstrip(".").isdigit() and ". " in l[:6]]

fail = 0
with tempfile.TemporaryDirectory() as d:
    for i, (name, data, line, text) in enumerate(BAD):
        path = os.path.join(d, f"bad{i}.ini")
        open(path, "wb").write(data)
        out = run(path)
        ok = "Nothing was changed" in out and text in out and START[0] in out and START[3] in out and "Name index: 4 entries" in out and "Index check: consistent" in out
        if line is not None:
            ok = ok and f"Line {line}: " in out
        if not ok:
            msg=[l for l in out.splitlines() if "Could not" in l or "Loaded" in l]; print(f"FAIL  bad file: {name}: expected line {line}, {text!r}; got {msg}"); fail += 1
    print(f"{'pass' if not fail else 'FAIL'}  {len(BAD)} bad files each rejected with the right message, party unchanged")
    for i, (name, data, lines, count) in enumerate(GOOD):
        path = os.path.join(d, f"good{i}.ini")
        open(path, "w").write(data)
        out = run(path)
        got = listing(out)
        ok = f"Loaded {count} characters from" in out and f"Name index: {count} entries" in out and "Index check: consistent" in out and len(got) == len(lines) and all(g.startswith(w) or g == w for g, w in zip(got, lines))
        if count == 0:
            ok = ok and "The party is empty" not in out.split("Loaded")[0]
        if not ok:
            print(f"FAIL  good file: {name}\n--- output:\n{out}"); fail += 1
    print(f"{'pass' if not fail else 'FAIL'}  {len(GOOD)} unusual but valid files loaded")
    # a missing file, a directory, and a file over 1 MiB
    mp = os.path.join(d, "missing.ini")
    miss = run(mp)
    if f"Could not read {mp}: No such file or directory.\n" not in miss or START[3] not in miss or "Index check: consistent" not in miss: print("FAIL  missing file\n" + miss); fail += 1
    dirout = run(d)
    if f"Could not read {d}: Is a directory.\n" not in dirout and f"Could not read {d}: " not in dirout or START[3] not in dirout: print("FAIL  directory\n" + dirout); fail += 1
    big = os.path.join(d, "big.ini"); open(big, "w").write("format=1\n" + "# x\n" * 300000)
    bigout = run(big)
    if f"Could not read {big}: File too large.\n" not in bigout or START[3] not in bigout: print("FAIL  big file\n" + bigout); fail += 1
    print(f"{'pass' if not fail else 'FAIL'}  missing file, a directory, and a file over 1 MiB are reported, party unchanged")
sys.exit(1 if fail else 0)
