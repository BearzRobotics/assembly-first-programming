#!/bin/sh
# compile one C file for several targets with `zig cc` and say what each result is (none of them is run, except the native one)
set -e
mkdir -p ../out/cross
for t in x86_64-linux-musl aarch64-linux-musl riscv64-linux-musl arm-linux-musleabihf x86_64-windows-gnu; do
    zig cc -target $t h.c -o ../out/cross/h-$t
    printf '%-24s %s\n' "$t" "$(file -b ../out/cross/h-$t | cut -d, -f1-2 | sed 's/ version 1 (SYSV)//')"
done
../out/cross/h-x86_64-linux-musl
