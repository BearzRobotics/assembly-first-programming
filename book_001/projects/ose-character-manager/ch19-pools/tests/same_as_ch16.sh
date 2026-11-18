#!/bin/sh
# Chapter 19 changed where memory comes from, not what the program does: every session test of Chapter 16 must give the SAME output
# here, except for the two menu lines this chapter added (g and k). The expected outputs of ../ch16-columns are the reference.
cd "$(dirname "$0")/.." || exit 2
n=0; bad=0
for old in ../ch16-columns/tests/*.out; do
  b=$(basename "$old" .out)
  [ -f "tests/$b.in" ] || { echo "FAIL  tests/$b.in is missing"; bad=1; continue; }
  if ./character < "tests/$b.in" | grep -v '^[gk]) ' | cmp -s - "$old"; then n=$((n + 1)); else echo "FAIL  $b differs from Chapter 16"; bad=1; fi
done
[ "$bad" -eq 0 ] && echo "pass  $n session tests give Chapter 16's output (apart from the two new menu lines)"
exit $bad
