#!/bin/bash
# hang_diag.sh - look at the hung `hang` program from outside: its threads, where each waits, and the two numbers that explain it.
cd "$(dirname "$0")" || exit 2
ATTACH=1 ./zig-out/bin/hang 2>/dev/null &
pid=$!
for _ in $(seq 100); do [ "$(ls /proc/$pid/task 2>/dev/null | wc -l)" = 2 ] && break; sleep 0.1; done
sleep 1
echo "threads: $(ls /proc/$pid/task | wc -l); state of each: $(for t in /proc/$pid/task/*; do awk '{print $3}' $t/stat; done | tr '\n' ' ')"
echo "--- strace of 2 seconds, all threads:"
timeout 2 strace -f -p $pid 2>&1 | grep -oE 'FUTEX_WAIT(_PRIVATE)?, [0-9]+' | sort
echo "--- gdb:"
gdb -q -batch -p $pid -ex 'set debuginfod enabled off' -ex 'thread apply all bt 6' -ex 'thread 2' -ex 'frame function hang.worker' -ex 'p seen' -ex 'p sum' 2>&1 \
  | grep -E '^(#[0-9]+ |\$[0-9]+ =)' | sed -E 's/^#([0-9]+) +(0x[0-9a-f]+ in )?/#\1 /; s/ \(.*//' | awk '!seen[$0]++'
kill -9 $pid 2>/dev/null; wait $pid 2>/dev/null
exit 0
