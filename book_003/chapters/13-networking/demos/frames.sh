#!/bin/bash
# The LPQ server: pipelined frames in one write, frames dribbled one byte at a time, and an oversize length.
. ./demos/lib.sh
start "$T/f" $B/framed 19503 --max 3
echo "-- one write, five frames"
$B/znet frame 127.0.0.1 19503 E hi U abc S abc C x Z q
echo "-- one byte at a time"
$B/znet frame 127.0.0.1 19503 --split E hello Q x
echo "-- length 1025"
exec 3<>/dev/tcp/127.0.0.1/19503
printf '\x04\x01' >&3
head -c 19 <&3 | xxd
exec 3>&-
wait %1
echo "-- server log"
cat "$T/f"
