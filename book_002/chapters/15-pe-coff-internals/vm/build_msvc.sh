#!/bin/sh
# builds hello_msvc.exe (+ .pdb) for the msvc target: usage build_msvc.sh OUTDIR  (Linux, LLVM 21)
set -e
here=$(cd "$(dirname "$0")/.." && pwd); out=${1:?outdir}; mkdir -p "$out"
llvm-dlltool -m i386:x86-64 -d "$here/samples/vm/kernel32.def" -l "$out/kernel32.lib"
clang --target=x86_64-pc-windows-msvc -O1 -g -gcodeview -nostdlib -fuse-ld=lld -Wl,/entry:mainCRTStartup,/subsystem:console,/debug,/pdb:"$out/hello_msvc.pdb",/brepro \
  -o "$out/hello_msvc.exe" "$here/samples/vm/hello_msvc.c" "$out/kernel32.lib"
