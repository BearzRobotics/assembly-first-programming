#!/bin/sh
# syscalltab.sh NAME...: "number name abi" rows for x86-64 from the cached kernel table (reference/manuals/vendor/syscall_64.tbl).
T="$(dirname "$0")/../../../reference/manuals/vendor/syscall_64.tbl"
for n in "$@"; do awk -v n="$n" '$1 !~ /^#/ && $3 == n && $2 != "x32" {printf "%4d  %-16s %s\n", $1, $3, $2}' "$T"; done
