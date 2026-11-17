#!/bin/sh
# zcc.sh FILE.tl [OUT]: the whole toolchain by hand: compiler -> assembler -> linker. Set ZCFLAGS=-O to optimize.
set -e
here=$(cd "$(dirname "$0")" && pwd)
src=$1
out=${2:-${src%.tl}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$here/zig-out/bin/${ZC:-zc}" $ZCFLAGS "$src" > "$work/prog.s"                      # 1. Tiny -> assembly text
llvm-mc -filetype=obj -triple=x86_64-linux-gnu "$work/prog.s" -o "$work/prog.o"    # 2. assembly -> object file
ld -o "$out" "$work/prog.o" "$here/zig-out/lib/rt.o"                               # 3. objects -> executable
