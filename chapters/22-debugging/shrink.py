#!/usr/bin/env python3
# shrink.py - make a failing input as SMALL as possible ("delta debugging", the ddmin idea).
#
#   python3 -I shrink.py [--chars] PROGRAM MODEL_COMMAND  INPUT_FILE
#
# PROGRAM is run with the input on standard input; MODEL_COMMAND (a Python script, run with python3) gets the same
# input and says what the output SHOULD be. The input FAILS if the two outputs differ. shrink.py repeatedly removes
# lines (halves, then quarters, then one at a time) as long as the input still fails, and prints the smallest input
# it finds: usually a handful of lines, however long the original was. With --chars, if one line is left, it then
# removes CHARACTERS from that line the same way (useful when each line is long, such as a bracket string).
import subprocess, sys

def run(cmd, text):
    return subprocess.run(cmd, input=text, capture_output=True, text=True, timeout=20).stdout

def make_fails(program, model):
    def fails(lines):
        text = "".join(lines)
        return run([program], text) != run(["python3", "-I", model], text)
    return fails

def ddmin(lines, fails):
    """Return a smaller list of lines that still fails (1-minimal: removing any one line makes it pass)."""
    n = 2
    while len(lines) >= 2:
        chunk = max(1, len(lines) // n)
        removed = False
        for start in range(0, len(lines), chunk):
            candidate = lines[:start] + lines[start + chunk:]      # drop one chunk
            if candidate and fails(candidate):
                lines, n, removed = candidate, max(n - 1, 2), True
                break
        if not removed:
            if chunk == 1:
                break
            n = min(len(lines), n * 2)
    return lines

if __name__ == "__main__":
    args = sys.argv[1:]
    chars = "--chars" in args
    args = [a for a in args if a != "--chars"]
    program, model, path = args[:3]
    lines = open(path).read().splitlines(keepends=True)
    fails = make_fails(program, model)
    if not fails(lines):
        sys.exit("that input does not fail: nothing to shrink")
    small = ddmin(lines, fails)
    if chars and len(small) == 1:
        text = small[0].rstrip("\n")
        letters = ddmin(list(text), lambda cs: fails(["".join(cs) + "\n"]))
        small = ["".join(letters) + "\n"]
    sys.stderr.write(f"shrunk {len(lines)} lines to {len(small)}" + (f" line of {len(small[0].rstrip())} characters" if chars and len(small) == 1 else "") + "\n")
    sys.stdout.write("".join(small))
