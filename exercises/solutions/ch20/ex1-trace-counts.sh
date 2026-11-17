#!/bin/sh
# ex1-trace-counts.sh - Chapter 20, guided exercise 1: partition 16 sorted, 16 equal, and 16 reversed numbers and report, from
# the trace the library's quicksort prints, how many swaps (E2 events) the partition made and where the pivot landed (E3).
# Run:  sh ex1-trace-counts.sh      (builds ./trace in the chapter directory if needed)
cd "$(dirname "$0")/../../../chapters/20-sorting-and-bitsets" || exit 2
[ -x ./trace ] || make -s trace
for kind in "sorted:0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15" "equal:5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5" "reversed:15 14 13 12 11 10 9 8 7 6 5 4 3 2 1 0"; do
  name=${kind%%:*}; numbers=${kind#*:}
  out=$(printf 'q %s\n' "$numbers" | ./trace)
  swaps=$(printf '%s\n' "$out" | grep -c '^E2')
  pivot=$(printf '%s\n' "$out" | grep '^E3' | head -1 | cut -d' ' -f4)
  echo "$name: $swaps swaps, pivot placed at index $pivot"
done
