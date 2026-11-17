#!/bin/bash
. ./demos/lib.sh
cat > $T/conf <<EOF
[service web]
command = $B/svc serve web
EOF
$B/zsup --daemon --pidfile $T/zsup.pid --log $T/log --socket $T/ctl $T/conf
echo "zsup --daemon returned with status $?"
for _ in $(seq 250); do [ -s $T/zsup.pid ] && [ -S $T/ctl ] && break; sleep 0.02; done
ctl wait web running >/dev/null
pid=$(cat $T/zsup.pid)
echo "controlling terminal: '$(ps -o tty= -p $pid | tr -d ' ')'"
echo "socket file mode: $(stat -c %a $T/ctl)"
ctl status
ctl shutdown
for _ in $(seq 250); do kill -0 $pid 2>/dev/null || break; sleep 0.02; done
kill -0 $pid 2>/dev/null && echo "daemon still running" || echo "daemon gone"
[ -e $T/zsup.pid ] && echo "pid file left behind" || echo "pid file removed"
tail -n 1 $T/log
