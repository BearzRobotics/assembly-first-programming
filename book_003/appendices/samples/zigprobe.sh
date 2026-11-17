#!/bin/sh
# zigprobe.sh NAME 'zig expression or declarations': compile a tiny file with Zig 0.17.1 and print "NAME: accepted" or the first error line.
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
printf 'const std = @import("std");\npub fn main() void {\n%s\n}\n' "$2" > "$d/p.zig"
if out=$(cd "$d" && zig build-obj p.zig -fno-emit-bin 2>&1); then echo "$1: accepted"; else echo "$1: rejected: $(echo "$out" | grep -m1 'error:' | sed 's/^[^ ]* //')"; fi
