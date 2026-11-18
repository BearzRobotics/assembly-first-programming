#!/bin/sh
# ex2-cutoff.sh - Chapter 20, guided exercise 2: how does the insertion-sort cutoff change the comparisons of quicksort?
# Rebuilds sortbench (2000 pseudo-random numbers, library quicksort) with QUICK_CUTOFF = 3, 12, 64, and 2000 (insertion sort only).
# QUICK_CUTOFF must be at least 3: the median of three needs three elements.   Run:  sh ex2-cutoff.sh
cd "$(dirname "$0")/../../../chapters/20-sorting-and-bitsets" || exit 2
tmp=$(mktemp -d)
for cutoff in 3 12 64 2000; do
  llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../projects/ose-character-manager/lib/ --defsym N=2000 --defsym ALGO=2 --defsym DATA=0 \
    --defsym QUICK_CUTOFF=$cutoff -o "$tmp/b.o" sortbench.asm && ld -o "$tmp/b" "$tmp/b.o"
  echo "cutoff $cutoff: $("$tmp/b" | grep compares)"
done
rm -r "$tmp"
