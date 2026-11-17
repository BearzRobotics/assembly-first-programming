#!/bin/sh
# the same C file against two glibc versions: Zig carries the headers and symbol tables of every glibc version it supports
mkdir -p ../out/glibc
echo "== -target x86_64-linux-gnu.2.17"
zig cc -target x86_64-linux-gnu.2.17 r.c -o ../out/glibc/r-2.17 2>&1 | head -1 | sed 's/^[^ ]*r.c:[0-9:]* //'
echo "== -target x86_64-linux-gnu.2.28"
zig cc -target x86_64-linux-gnu.2.28 r.c -o ../out/glibc/r-2.28 && objdump -T ../out/glibc/r-2.28 | grep -o 'GLIBC_[0-9.]*' | sort -u | tr '\n' ' '
echo
