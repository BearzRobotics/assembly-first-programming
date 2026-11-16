#!/bin/sh
# Roll with 300 different seeds (6 scores each = 1800 scores) and check, using only the program's output:
#   - every score is in 3..18
#   - every printed modifier agrees with the simplified rule (3-8 -> -1, 9-12 -> 0, 13-18 -> +1)
#   - the average is close to the theoretical mean of 3d6, which is 10.5
# The seeds are fixed, so the result is the same on every run.
cd "$(dirname "$0")/.." || exit 2
seed=1
while [ "$seed" -le 300 ]; do
  printf '5\n%s\n4\nq\n' "$seed" | ./character | grep -E '^(STR|INT|WIS|DEX|CON|CHA) '
  seed=$((seed + 1))
done | awk '
  { score = $2 + 0; mod = $4; sub(/\)/, "", mod); gsub(/ /, "", mod)
    want = (score < 9) ? "-1" : ((score < 13) ? "0" : "+1")
    n++; total += score
    if (score < 3 || score > 18) { print "FAIL score out of range: " $0; bad++ }
    if (mod != want)             { print "FAIL wrong modifier: " $0;     bad++ } }
  END { mean = total / n
        printf "%d scores, mean %.3f (expected 10.5)\n", n, mean
        if (mean < 10.2 || mean > 10.8) { print "FAIL mean too far from 10.5"; bad++ }
        exit bad > 0 }'
