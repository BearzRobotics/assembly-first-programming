#!/bin/bash
# modes.sh - build src/overflow.zig in the four optimization modes into out/modes/ and run `overflow trap 255` in each (section 3.8).
# Prints the exit status of each run; the Debug and ReleaseSafe builds panic (status 134 = 128 + SIGABRT).
cd "$(dirname "$0")"; mkdir -p out/modes
for m in Debug ReleaseSafe ReleaseFast ReleaseSmall; do
  zig build-exe src/overflow.zig -O $m -femit-bin=out/modes/overflow-$m >/dev/null 2>&1 || { echo "$m: build failed"; continue; }
  case $m in
    Debug|ReleaseSafe) st=$(sh -c "./out/modes/overflow-$m trap 255 >/dev/null 2>&1; echo \$?" 2>/dev/null); echo "$m: exit status $st" ;;
    *) echo "$m: built (the check is gone; the result of 255 + 1 is not defined, so it is not shown)" ;;
  esac
done
