#!/bin/sh
# compiler-rt: where a 128-bit division comes from
mkdir -p ../out/rt
zig build-obj -O ReleaseSmall -target x86_64-linux-none d.zig -femit-bin=../out/rt/d.o
echo "== in the object d.o"
nm ../out/rt/d.o
zig build-exe -O ReleaseSmall -fno-strip -target x86_64-linux-none m.zig ../out/rt/d.o -femit-bin=../out/rt/m
echo "== in the executable"
nm ../out/rt/m | grep -E 'div128|udivti3' | sed 's/^0*//' | awk '{print $2, $3}'
