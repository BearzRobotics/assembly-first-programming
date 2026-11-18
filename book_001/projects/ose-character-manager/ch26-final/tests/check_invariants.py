# check_invariants.py - the debug build's invariant checks: silent on correct data, loud and exact on a planted bug.
import subprocess, sys
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1
# 1. the build with a planted bug: option 2 (edit a score) sets the level to 0 afterwards
p = subprocess.run(["./character_corrupt"], input="2\n1\n10\n8\nq\n", capture_output=True, text=True, timeout=20)
check(p.returncode == 70 and "INVARIANT VIOLATED: level (character 1)" in p.stderr,
      "the planted bug (level 0) is caught before the next prompt: exit 70 and 'level (character 1)'", p.stderr + str(p.returncode))
check("Updated." in p.stdout and p.stdout.count("1) Show character sheet") == 1,
      "...it is caught at the first prompt after the damage, before the menu is shown again")
# 2. the same keystrokes on the normal build: no check, the program carries on with the corrupt data
p = subprocess.run(["./character"], input="2\n1\n10\n8\nq\n", capture_output=True, text=True, timeout=20)
check(p.returncode == 0, "(the normal build never has the check: it exits 0)")
# 3. the planted bug on a different character (choose the second character first)
p = subprocess.run(["./character_corrupt"], input="9\n2\n2\n1\n10\nq\n", capture_output=True, text=True, timeout=20)
check(p.returncode == 70 and "(character 2)" in p.stderr, "the message names the right character (the second)", p.stderr)
# 4. a column that loses an element (Chapter 16): the check that all seven columns have the same length catches it
p = subprocess.run(["./character_columnbug"], input="2\n1\n10\n8\nq\n", capture_output=True, text=True, timeout=20)
check(p.returncode == 70 and "INVARIANT VIOLATED: the party's columns have different lengths" in p.stderr,
      "a column that lost an element is caught before the next prompt: exit 70 and 'the party's columns have different lengths'", p.stderr + str(p.returncode))
# 5. an index that is not told that rows moved (Chapter 17): removing the first character leaves every later entry pointing
#    one row too high, and the check that every name is in the index at its own row catches it before the next prompt
p = subprocess.run(["./character_indexbug"], input="r\nBrannoc Thistledown\nq\n", capture_output=True, text=True, timeout=20)
check(p.returncode == 70 and "INVARIANT VIOLATED: the name index disagrees with the party" in p.stderr,
      "an index that missed a removal is caught before the next prompt: exit 70 and 'the name index disagrees with the party'", p.stderr + str(p.returncode))
p = subprocess.run(["./character_debug"], input="r\nBrannoc Thistledown\nu\nq\n", capture_output=True, text=True, timeout=20)
check(p.returncode == 0, "(the same removal and undo on the correct debug build: no check fires, exit 0)")
sys.exit(1 if fail else 0)
