#!/bin/bash
# tsan.sh - the racy counter under ThreadSanitizer: what it reports, tidied, and how the process ends.
cd "$(dirname "$0")" || exit 2
out=$(./out/tsan/bin/tsan_race 2>&1); st=$?
echo "$out" | grep -E 'WARNING: ThreadSanitizer|Location is global|SUMMARY' | sed -E 's/\(pid=[0-9]+\)/(pid=N)/; s#/[^ ]*/(tsan_race\.zig)#\1#; s/ at 0x[0-9a-f]+//; s/\.zig:11:[0-9]+/.zig:11/; s/ \(tsan_race\+0x[0-9a-f]+\)//' | sort -u
echo "exit status $st"
