#!/bin/sh
# Every Chapter 16 session test must give the same output here, except for the three new menu lines (o, m, M).
cd "$(dirname "$0")/.." || exit 2
fail=0; n=0
for in in ../ch16-columns/tests/*.in; do
  want=${in%.in}.out
  n=$((n + 1))
  if ./character < "$in" | grep -v -e '^o) Order the party' -e '^m) Mark or unmark' -e '^M) List the marked' | cmp -s "$want" -; then :; else echo "FAIL  differs from Chapter 16: $in"; fail=1; fi
done
[ $fail -eq 0 ] && echo "pass  all $n Chapter 16 session tests give the same output (apart from the three new menu lines)"
exit $fail
