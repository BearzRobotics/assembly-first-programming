#!/bin/bash
# procinfo.sh - start the sample "holder", read what /proc says about it, stop it.
cd "$(dirname "$0")"
./out/holder > out/holder.out < /dev/null &
pid=$!
while ! grep -q holding out/holder.out 2>/dev/null; do sleep 0.05; done
echo "--- /proc/PID/status (two fields)"
grep -E '^(Name|State):' /proc/$pid/status | tr '\t' ' '
echo "--- /proc/PID/fd (descriptors 3 and above)"
for f in /proc/$pid/fd/*; do n=${f##*/}; [ "$n" -ge 3 ] && echo "$n -> $(readlink "$f")"; done
echo "--- /proc/PID/maps (the program's own file and the file it mapped)"
grep -E '/(holder|hostname)$' /proc/$pid/maps | awk '{n=split($6,a,"/"); print $2, a[n]}' | sort -u
kill $pid; wait $pid 2>/dev/null
