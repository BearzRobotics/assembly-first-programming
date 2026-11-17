#!/bin/sh
# One line per cross-compiled hello: target, then what `file` says it is. Nothing is run: no foreign-architecture emulator is installed.
for t in x86_64-linux-musl aarch64-linux-musl riscv64-linux-musl arm-linux-musleabihf x86_64-windows wasm32-wasi; do
  f="$(dirname "$0")/out/hello-$t"
  printf '%-22s %s\n' "$t" "$(file -b "$f" | cut -d, -f1-2 | sed 's/, version.*//')"
done
