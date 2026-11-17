#!/bin/bash
. ./demos/lib.sh
$B/fifo "$T/queue"
echo "--- two unrelated shell processes, one FIFO"
mkfifo "$T/q2"
stat -c 'type: %F' "$T/q2"
cat "$T/q2" &
echo "written by a different process" > "$T/q2"
wait
