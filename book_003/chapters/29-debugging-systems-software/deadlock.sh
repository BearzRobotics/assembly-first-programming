#!/bin/bash
# deadlock.sh - look at a deadlocked program from outside: /proc for what each thread is doing, gdb for where.
cd "$(dirname "$0")" || exit 2
ATTACH=1 ./zig-out/bin/stall deadlock 2>/dev/null &
pid=$!
for _ in $(seq 150); do [ "$(ls /proc/$pid/task 2>/dev/null | wc -l)" = 3 ] && break; sleep 0.1; done
sleep 1                                                       # let both workers take their first lock and block on the second
echo "threads: $(ls /proc/$pid/task | wc -l)"
echo "cpu state of each thread: $(for t in /proc/$pid/task/*; do awk '{print $3}' $t/stat; done | sort | uniq -c | tr -s ' ' | tr '\n' ' ')"
gdb -q -batch -p $pid -ex 'set debuginfod enabled off' -ex 'thread apply all bt 4' 2>&1 | grep -E '^#[0-9]+ ' | sed -E 's/^#([0-9]+) +(0x[0-9a-f]+ in )?/#\1 /; s/ \(.*//' | sort | uniq -c | sort -k2,2 | sed -E 's/^ +//'
kill -9 $pid; wait $pid 2>/dev/null
exit 0
