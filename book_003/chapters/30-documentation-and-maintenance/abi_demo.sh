#!/bin/bash
# abi_demo.sh good|wrong - run the 1.0.0-era C caller (c/old_caller.c) against the real 1.1.0 library or against the "tempting"
# 1.1.0 in which TallyCounts itself grew a field. Prints what the caller saw.
cd "$(dirname "$0")" || exit 2
case $1 in good) src=src ;; wrong) src=versions/v1.1.0-wrong ;; *) echo "usage: abi_demo.sh good|wrong"; exit 2 ;; esac
mkdir -p "out/abi/$1"
[ "out/abi/$1/libtally.so" -nt "$src/capi.zig" ] || zig build-lib -dynamic -OReleaseSmall --name tally --cache-dir .zig-cache -femit-bin="out/abi/$1/libtally.so" "$src/capi.zig" || exit 1
gcc -O0 -o "out/abi/$1/old_caller" c/old_caller.c -Lout/abi/"$1" -ltally || exit 1
LD_LIBRARY_PATH="out/abi/$1" "out/abi/$1/old_caller"
