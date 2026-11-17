#!/bin/bash
. ./demos/lib.sh
cat > $T/conf <<EOF
[service a]
command = $B/svc serve a-v1

[service b]
command = $B/svc serve b
EOF
supervise
sleep 0.3
cat > $T/conf <<EOF
[service a]
command = $B/svc serve a-v2

[service c]
command = $B/svc serve c
EOF
echo "--- reload with a changed a, b removed, c added"
ctl reload
ctl wait c running >/dev/null
ctl wait a running >/dev/null
sleep 0.3
ctl status
printf '[service a]\ncommand = %s/svc serve a-v3\nrestart = sometimes\n' $B > $T/conf
echo "--- reload with a mistake in the file"
ctl reload
tail -n 1 $T/log | sed "s|$T/||"
ctl status
echo "--- the lines about a and b"
svclog a | grep -v ready
svclog b | grep -v ready
