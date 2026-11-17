#!/bin/bash
. ./demos/lib.sh
$B/daemonize $T/pid $T/log
echo "the command returned; the daemon runs on"
for _ in $(seq 250); do [ -s $T/pid ] && [ -s $T/log ] && grep -q 'working directory' $T/log && break; sleep 0.02; done
cat $T/log
pid=$(cat $T/pid)
sid=$(ps -o sid= -p $pid | tr -d ' ')
echo "ps: tty is '$(ps -o tty= -p $pid | tr -d ' ')'; the session id is the pid: $([ "$sid" = "$pid" ] && echo yes || echo no)"
rm $T/pid
for _ in $(seq 250); do kill -0 $pid 2>/dev/null || break; sleep 0.02; done
kill -0 $pid 2>/dev/null && echo "still running" || echo "the daemon exited when the pid file was removed"
