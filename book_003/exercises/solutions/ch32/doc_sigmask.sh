#!/bin/bash
# Documentation exercise: signal(7) says the signal mask survives fork AND execve. Show it: the blocked-signals mask of a service
# started by the reference supervisor, and by the same supervisor with the one line that resets the mask left out.
# Usage: doc_sigmask.sh
BIN=$(dirname "$0")/../../../chapters/32-project-process-supervisor/zig-out/bin
BIN=$(cd "$BIN" && pwd)
T=$(mktemp -d); trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT
echo "[service nap]
command = /bin/sleep 300" > "$T/conf"
for sup in minisup minisup-nomask; do
    "$BIN/$sup" --log "$T/log.$sup" "$T/conf" &
    P=$!
    for _ in $(seq 100); do pgrep -f "^/bin/sleep 300" >/dev/null && break; sleep 0.05; done
    S=$(pgrep -P $P -f "sleep 300" | head -1)
    printf '%-15s service blocks: %s\n' "$sup" "$(grep SigBlk /proc/$S/status | cut -f2)"
    kill -KILL $S 2>/dev/null; kill -TERM $P 2>/dev/null; wait $P 2>/dev/null
    pkill -KILL -f "^/bin/sleep 300" 2>/dev/null
done
exit 0
