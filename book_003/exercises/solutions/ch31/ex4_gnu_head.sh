#!/bin/bash
# Exercise 4: three things GNU head does that the specification of zhead leaves out. Usage: ex4_gnu_head.sh
export LC_ALL=C
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
printf 'l1\nl2\nl3\nl4\nl5\n' > "$d/f"
echo "--- head -n -2 f (all but the last 2 lines)"; head -n -2 "$d/f"
echo "--- head -c -12 f (all but the last 12 bytes)"; head -c -12 "$d/f"; echo
echo "--- head -n 1 - - < f (a second - after a regular file on standard input)"; head -n 1 - - < "$d/f"
