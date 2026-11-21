#!/usr/bin/env python3 -I
"""mutants.py - test the tests.  Each mutant is the implementation with one deliberate fault; a good harness must notice it.
For every mutant, difftest's generator is run (same seed each time, stopping at the first difference) and the case where it was
caught is reported.  A mutant that survives all the cases is either invisible to the generator or, as the last one is, equivalent."""
import os
import random
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common
import difftest

MUTANTS = [
    ("limit off by one", 'MAXLINE = 4096', 'MAXLINE = 4097'),
    ("CR not removed", 'if raw.endswith(b"\\r"):', 'if False:'),
    ("NUL ignored", 'raw = raw.split(b"\\0", 1)[0]', 'pass'),
    ("width ignores -w", 'widths[j] = max(widths[j], len(cut(f)))', 'widths[j] = max(widths[j], len(f))'),
    ("rule drops last column", 'b"  ".join(b"-" * w for w in widths))', 'b"  ".join(b"-" * w for w in widths[:-1]))'),
    ("header counts as data", '(k == 0 and opts["header"])', 'False'),
    ("empty cell breaks numeric", '            if f:\n                if re.fullmatch', '            if True:\n                if re.fullmatch'),
    ("-w 1 gives empty cell", 'f[: maxw - 1] + b"~"', 'f[: maxw - 1] + (b"~" if maxw > 1 else b"")'),
    ("equivalent: split once or all", 'raw.split(b"\\0", 1)[0]', 'raw.split(b"\\0")[0]'),
]

# three more faults for the exercise: the 55 cases of cases/cases.py do not catch them (python3 mutants.py --conform --harder)
HARDER = [
    ("all trailing CRs removed", 'raw = raw[:-1]', 'raw = raw.rstrip(b"\\r")'),
    ("a lone - is a number", 'if re.fullmatch(rb"-?[0-9]+", f):', 'if re.fullmatch(rb"-?[0-9]*", f):'),
    ("any whitespace trimmed at the end", 'cells).rstrip(b" "))', 'cells).rstrip())'),
]


def killed_by_cases(impl, extra):
    """Run the specification's own cases (conform.py) against the mutant: True if at least one case fails."""
    import subprocess
    cmd = [sys.executable, "-I", os.path.join(HERE, "conform.py")] + (["--extra", extra] if extra else []) + [impl[-1]]
    return subprocess.run(cmd, capture_output=True, text=True).returncode != 0


def main():
    global MUTANTS
    if "--harder" in sys.argv:
        MUTANTS = HARDER
    if "--conform" in sys.argv:
        extra = sys.argv[sys.argv.index("--extra") + 1] if "--extra" in sys.argv else None
        src = open(os.path.join(HERE, "impl", "tabfmt.py")).read()
        tmp = tempfile.mkdtemp(prefix="mutants-")
        alive = []
        for name, old, new in MUTANTS:
            path = os.path.join(tmp, "m.py")
            open(path, "w").write(src.replace(old, new))
            if not killed_by_cases([sys.executable, path], extra):
                alive.append(name)
            print("%-28s %s" % (name, "killed by the cases" if name not in alive else "SURVIVED the cases"))
        shutil.rmtree(tmp)
        print("%d mutants, %d survived the cases" % (len(MUTANTS), len(alive)))
        return
    count = 700
    src = open(os.path.join(HERE, "impl", "tabfmt.py")).read()
    work = common.workdir()
    tmp = tempfile.mkdtemp(prefix="mutants-")
    survivors = 0
    for name, old, new in MUTANTS:
        assert src.count(old) == 1, name
        path = os.path.join(tmp, "m.py")
        open(path, "w").write(src.replace(old, new))
        impl = [sys.executable, "-I", path]
        rng = random.Random(1)
        caught = None
        for k in range(1, count + 1):
            c = difftest.make_case(rng)
            if c["tag"] == "wbad":
                continue                                  # the documented deviation D1 is not a fault
            if common.run(common.REF, c["argv"], c["stdin"], cwd=work) != common.run(impl, c["argv"], c["stdin"], cwd=work):
                caught = (k, c["tag"])
                break
        if caught:
            print("%-28s caught by case %3d (%s)" % (name, caught[0], caught[1]))
        else:
            survivors += 1
            print("%-28s SURVIVED %d cases" % (name, count))
    shutil.rmtree(tmp)
    shutil.rmtree(work)
    print("%d mutants, %d survived" % (len(MUTANTS), survivors))


if __name__ == "__main__":
    main()
