#!/bin/bash
. ./demos/lib.sh
cat > $T/conf <<EOF
[service db]
command = $B/svc serve db

[service app]
command = $B/svc serve app

[service web]
command = $B/svc serve web
EOF
supervise
sleep 0.3
echo "--- start order"
grep -E 'zsup: [a-z]+: started' $T/log
ctl shutdown
timeout 10 tail --pid=$SUP_PID -f /dev/null
echo "--- stop order"
grep -E 'zsup: [a-z]+: stopping' $T/log
tail -n 1 $T/log
