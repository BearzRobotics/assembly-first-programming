#!/bin/bash
. ./demos/lib.sh
cat > $T/conf <<EOF
[service polite]
command = $B/svc serve polite
stop_timeout_ms = 2000

[service stubborn]
command = $B/svc stubborn stubborn
stop_timeout_ms = 200
EOF
supervise
sleep 0.3
ctl stop polite
ctl stop stubborn
ctl wait polite stopped >/dev/null
ctl wait stubborn stopped >/dev/null
svclog polite
svclog stubborn
ctl status
