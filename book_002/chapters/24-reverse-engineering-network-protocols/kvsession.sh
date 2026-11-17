#!/bin/bash
# kvsession.sh SERVER CLIENT LOG [COMMAND...] - run one KVP session through the recording proxy of Chapter 13.
#   SERVER is a command that takes the port as its last argument (./out/kvd, "python3 kvpserver.py"); it serves 127.0.0.1:18401.
#   CLIENT is a command that takes PORT COMMAND... (./out/kvc, "python3 kvpclient.py"); it is pointed at the proxy, 127.0.0.1:18402.
#   LOG gets the proxy's log (one line per message, see recproxy.py). The client's own output is printed.
# Everything is started and stopped here; nothing is left running.
cd "$(dirname "$0")" || exit 2
SERVER=$1; CLIENT=$2; LOG=$3; shift 3
mkdir -p out/demo
S=out/demo/server.$$ ; P=out/demo/proxy.$$
$SERVER 18401 > $S 2>&1 &
spid=$!
trap 'kill $spid $ppid 2>/dev/null; wait 2>/dev/null; rm -f $S $P' EXIT
for i in $(seq 1 100); do grep -q ready $S 2>/dev/null && break; sleep 0.05; done
python3 ../13-system-and-library-interfaces/recproxy.py 18402 18401 "$LOG" > $P 2>&1 &
ppid=$!
for i in $(seq 1 100); do grep -q ready $P 2>/dev/null && break; sleep 0.05; done
$CLIENT 18402 "$@"
status=$?
wait $ppid 2>/dev/null
exit $status
