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
exit $fail
