#!/bin/bash
# Run "make test" in every directory that has one; print a PASS/FAIL line for each, then clean up.
# Usage: tools/run_tests.sh [dir ...]   (default: every chapter, project stage, and solutions directory)
cd "$(dirname "$0")/.." || exit 2
dirs=("$@")
if [ ${#dirs[@]} -eq 0 ]; then
  dirs=(chapters/* projects/ose-character-manager/ch* projects/ose-character-manager/example-dod projects/ose-character-manager/checkpoint-* exercises/solutions/* debugging/solutions/*)
fi
fail=0
for b in debugging/broken/*/; do [ -f "$b/Makefile" ] && make -s -C "$b" >/dev/null 2>&1; done   # chapter 22 runs the broken programs
for d in "${dirs[@]}"; do
  [ -f "$d/Makefile" ] && grep -q '^test:' "$d/Makefile" || continue
  if out=$(make -C "$d" test 2>&1); then echo "PASS $d"; else echo "FAIL $d"; echo "$out" | tail -8; fail=1; fi
  make -C "$d" clean >/dev/null 2>&1
done
# chapters whose Makefile has no test target (or no Makefile) still get their prose checked
for d in chapters/*; do
  [ -f "$d/Makefile" ] && grep -q '^test:' "$d/Makefile" && continue
  if python3 -I tools/check_prose.py "$d" >/tmp/prose.$$ 2>&1; then echo "PASS $d (prose)"; else echo "FAIL $d (prose)"; tail -8 /tmp/prose.$$; fail=1; fi
  make -C "$d" clean >/dev/null 2>&1
done
rm -f /tmp/prose.$$
python3 -I tools/check_prose.py --only-exercises >/tmp/gaps.$$ 2>&1 || { echo "FAIL exercise gaps"; grep GAP /tmp/gaps.$$; fail=1; }
rm -f /tmp/gaps.$$
exit $fail
