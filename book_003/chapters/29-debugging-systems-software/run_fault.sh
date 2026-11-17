#!/bin/bash
# run_fault.sh VARIANT SCENARIO [ARG] - run one scenario of `fault` built as debug | safe | fast and print what it did, tidied:
# the panic text and frames (tidy.py), then how the process ended ("exit status N" or "killed by signal NAME (N)").
cd "$(dirname "$0")" || exit 2
case $1 in debug) bin=zig-out/bin/fault ;; safe) bin=out/safe/bin/fault ;; fast) bin=out/fast/bin/fault ;; *) echo "usage: run_fault.sh debug|safe|fast SCENARIO [ARG]"; exit 2 ;; esac
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
st=$( ( ulimit -c 0; "$bin" "${@:2}" >"$tmp" 2>&1; echo $? ) 2>/dev/null )
python3 -I tidy.py <"$tmp"
if [ $st -gt 128 ]; then echo "killed by signal $(kill -l $((st - 128))) ($((st - 128)))"; else echo "exit status $st"; fi
