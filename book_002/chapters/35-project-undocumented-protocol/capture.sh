#!/bin/sh
# capture.sh [SCRIPT [USER]] - start a fresh qtpd, put the recording proxy between it and qtpc, run the client with SCRIPT (default out/lab/session1.txt) as USER (default guest),
# print what the client printed ("client:") and the recording of the wire ("wire:"), then stop everything. Ports 18511 (server), 18513 (proxy).
# tcpdump and tshark cannot capture on the loopback interface without special privileges; recproxy.py records the same bytes (Chapter 13).
cd "$(dirname "$0")" || exit 1
SCRIPT=${1:-out/lab/session1.txt}; USER=${2:-guest}; LOG=$(mktemp)
out/qtpd 18511 out/lab/qtp.secret >/dev/null & SRV=$!
python3 -I recproxy.py 18513 18511 "$LOG" >/dev/null & PX=$!
sleep 0.5
echo "client:"; out/qtpc 18513 "$USER" out/lab/qtp.secret "$SCRIPT"
wait $PX 2>/dev/null
echo "wire:"; cat "$LOG"
kill $SRV 2>/dev/null; wait $SRV 2>/dev/null; rm -f "$LOG"
