#!/bin/bash
# Documentation exercise: getopt(3) on option permutation and POSIXLY_CORRECT, checked against GNU cat and our zcat.
# Usage: doc_getopt.sh [BINDIR]
export LC_ALL=C
BIN=${1:-$(dirname "$0")/../../../chapters/31-project-unix-utility-suite/zig-out/bin}
BIN=$(cd "$BIN" && pwd)
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; cd "$d" || exit 2
printf 'a\n' > a.txt
echo "--- man 3 getopt, the sentence about POSIXLY_CORRECT:"
man 3 getopt 2>/dev/null | col -b | grep -m1 -A3 'If the first character of optstring is' | tr -s ' \t' ' '
echo "--- cat a.txt -n";                 cat a.txt -n
echo "--- POSIXLY_CORRECT=1 cat a.txt -n"; POSIXLY_CORRECT=1 cat a.txt -n 2>&1
echo "--- zcat a.txt -n";                "$BIN/zcat" a.txt -n
echo "--- POSIXLY_CORRECT=1 zcat a.txt -n"; POSIXLY_CORRECT=1 "$BIN/zcat" a.txt -n 2>&1
