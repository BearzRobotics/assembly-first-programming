#!/bin/bash
. ./demos/lib.sh
cat > $T/conf <<EOF
[service flaky]
command = $B/svc exit 1
restart = on-failure
max_restarts = 4
backoff_ms = 100
backoff_max_ms = 1000
EOF
supervise --timestamps
ctl wait flaky failed 10000 >/dev/null
grep 'flaky: started' $T/log | sed -E 's/^\[ *([0-9]+)ms\].*/\1/' > $T/starts
prev=
n=0
while read t; do
  if [ -n "$prev" ]; then
    n=$((n+1)); want=$((100 << (n-1)))
    echo "wait before restart $n: at least $want ms: $([ $((t-prev)) -ge $want ] && echo yes || echo NO)"
  fi
  prev=$t
done < $T/starts
echo "started $(wc -l < $T/starts) times in all"
grep 'flaky: giving up' $T/log | sed -E 's/^\[ *[0-9]+ms\] //'
