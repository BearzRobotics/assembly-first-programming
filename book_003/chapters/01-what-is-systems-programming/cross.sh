#!/bin/bash
# cross.sh - build hello_std for four targets with the same Zig and report what each file is (Chapter 1, section 1.7).
cd "$(dirname "$0")"; mkdir -p out/cross
for t in x86_64-linux aarch64-linux riscv64-linux x86_64-windows; do
  zig build-exe src/hello_std.zig -target $t -O ReleaseSmall -femit-bin=out/cross/hello_std-$t >/dev/null 2>&1 || { echo "$t: build failed"; continue; }
  f=out/cross/hello_std-$t; [ $t = x86_64-windows ] && { mv $f $f.exe; f=$f.exe; }
  printf '%-16s %s\n' "$t" "$(file -b $f | cut -d, -f1-2)"
done
rm -f out/cross/*.pdb
