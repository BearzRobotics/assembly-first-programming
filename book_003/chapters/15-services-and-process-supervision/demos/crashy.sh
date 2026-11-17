#!/bin/bash
. ./demos/lib.sh
cat > $T/conf <<EOF
[service tick]
command = $B/svc tick tick 3 60
restart = no

[service crashy]
command = $B/svc crash 3 30
restart = on-failure
max_restarts = 2
backoff_ms = 50
EOF
supervise
ctl wait crashy failed 5000 >/dev/null
ctl wait tick stopped 5000 >/dev/null
echo "--- the log of crashy"
svclog crashy
echo "--- the log of tick"
svclog tick
echo "--- status"
ctl status
