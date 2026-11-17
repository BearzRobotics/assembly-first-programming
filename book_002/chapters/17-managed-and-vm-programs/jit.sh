#!/bin/bash
# jit.sh: which tiers of the JVM's compilers touch Hot.step? (-XX:+PrintCompilation prints one line per compilation: time, id, tier, method.)
# Times and ids change from run to run, so only the tier numbers are shown.
tiers() { java "$@" -XX:+PrintCompilation -cp out Hot | grep 'Hot::step' | grep -v 'made not entrant' | awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^Hot::step/) print $(i-1) }' | sort -u | tr '\n' ' '; }
echo "default:             tiers [$(tiers)]"
echo "-Xint (no JIT):      tiers [$(tiers -Xint)]"
echo "stop at level 1:     tiers [$(tiers -XX:TieredStopAtLevel=1)]"
