#!/bin/bash
# targets.sh - build src/layout.zig for several targets from this one machine and say what each result is (section 3.6).
cd "$(dirname "$0")"; mkdir -p out/targets
for t in x86_64-linux-musl x86_64-linux-gnu aarch64-linux-musl riscv64-linux-musl x86_64-windows-gnu; do
  f=out/targets/layout-$t
  zig build-exe src/layout.zig -target $t -O ReleaseSmall -femit-bin=$f >/dev/null 2>&1 || { echo "$t: build failed"; continue; }
  [ -f $f.exe ] && f=$f.exe; [ -f $f.wasm ] && f=$f.wasm
  printf '%-20s %s\n' "$t" "$(file -b $f | cut -d, -f1-3 | sed 's/, stripped//; s/, version 1 (SYSV)//')"
done
rm -f out/targets/*.pdb out/targets/*.o
