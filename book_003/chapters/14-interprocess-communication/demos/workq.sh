#!/bin/bash
echo "-- 3 workers, 5 chunks"
./zig-out/bin/workq --workers 3 --chunks 5
echo "-- the same, and worker 1 dies with its first job"
./zig-out/bin/workq --workers 3 --chunks 5 --crash 1
echo "-- one worker only, and it dies"
./zig-out/bin/workq --workers 1 --chunks 5 --crash 0 2>&1; echo "exit status $?"
