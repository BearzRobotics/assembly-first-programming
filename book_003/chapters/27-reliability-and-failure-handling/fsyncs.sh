#!/bin/sh
# fsyncs.sh COMMIT_EVERY - how many times does `kvlog serve` call fsync while storing ten values?
# (strace -f lists the calls; the count is what the chapter pins)
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT
strace -f -qq -e trace=fsync -o "$D/trace" ./zig-out/bin/kvlog serve "$D/db" --commit-every "$1" >/dev/null <<EOF
put a 1
put b 2
put c 3
put d 4
put e 5
put f 6
put g 7
put h 8
put i 9
put j 10
EOF
echo "commit-every $1: $(grep -c 'fsync(' "$D/trace") fsync calls for 10 puts"
