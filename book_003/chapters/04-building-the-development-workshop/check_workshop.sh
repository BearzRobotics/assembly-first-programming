#!/bin/bash
# check_workshop.sh - report which tools of the Book 3 workshop are installed, with their versions.
# Exit status 0 if every REQUIRED tool is present and Zig is exactly the pinned version; 1 otherwise.
# "needed later" tools never change the status; the chapters that use them say so.
PIN=0.17.1
missing=0

ver() { "$@" 2>&1 | grep -m1 .; }   # first line of a version command

tool() {                            # tool required|later NAME [VERSION COMMAND...]
  local kind=$1 name=$2; shift 2
  if command -v "$name" >/dev/null 2>&1; then
    local v=""; [ $# -gt 0 ] && v=$(ver "$@")
    printf '  ok       %-20s %s\n' "$name" "$v"
  elif [ "$kind" = required ]; then
    printf '  MISSING  %-20s (required)\n' "$name"; missing=1
  else
    printf '  missing  %-20s (needed later)\n' "$name"
  fi
}

echo "Zig (pinned: $PIN)"
if command -v zig >/dev/null 2>&1; then
  z=$(zig version)
  if [ "$z" = "$PIN" ]; then printf '  ok       %-20s %s\n' zig "$z"
  else printf '  WRONG    %-20s %s (this book is written for %s)\n' zig "$z" "$PIN"; missing=1; fi
else
  printf '  MISSING  %-20s (required)\n' zig; missing=1
fi

echo "Required"
tool required gdb      gdb --version
tool required strace   strace --version
tool required readelf  readelf --version
tool required objdump  objdump --version
tool required nm       nm --version
tool required ar       ar --version
tool required xxd      xxd --version
tool required make     make --version
tool required python3  python3 --version
tool required qemu-system-x86_64 qemu-system-x86_64 --version

echo "Needed later"
tool later lldb                lldb --version
tool later qemu-system-riscv64 qemu-system-riscv64 --version
tool later qemu-system-aarch64 qemu-system-aarch64 --version
tool later llvm-mc             llvm-mc --version
tool later ld                  ld --version
tool later gcc                 gcc --version
tool later mcopy               mcopy --version       # mtools: Chapters 10-11 (FAT images without mounting)
tool later mkfs.fat            mkfs.fat --help       # dosfstools: Chapters 10-11
tool later ip                  ip -V                 # iproute2: Chapter 13
tool later ping                ping -V               # iputils: Chapter 13
tool later ltrace              ltrace --version

[ $missing -eq 0 ] && echo "workshop: complete for Chapter 4" || echo "workshop: something required is missing or wrong"
exit $missing
