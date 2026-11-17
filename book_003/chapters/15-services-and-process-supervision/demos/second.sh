#!/bin/bash
. ./demos/lib.sh
cat > $T/conf <<EOF
[service web]
command = $B/svc serve web
EOF
supervise
echo "--- a second supervisor on the same socket"
$B/zsup --log $T/log2 --socket $T/ctl $T/conf 2>&1 | sed "s|$T/|TMP/|"; echo "status ${PIPESTATUS[0]}"
echo "--- a stale socket file (nobody listening)"
python3 -c "import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])" $T/stale
ls -l $T/stale | cut -c1
mv $T/ctl $T/ctl.live
timeout 20 $B/zsup --log $T/log3 --socket $T/stale $T/conf &
for _ in $(seq 250); do grep -q 'zsup: web: started' $T/log3 2>/dev/null && break; sleep 0.02; done
echo "the new supervisor took over the stale name and started web: $(grep -c 'zsup: web: started' $T/log3)"
timeout 5 $B/zsupctl --socket $T/stale shutdown
wait %2 2>/dev/null
mv $T/ctl.live $T/ctl
