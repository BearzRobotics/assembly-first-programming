#!/bin/sh
# an archive is a bag of objects; the linker takes only the members that satisfy an undefined symbol
set -e
D=../out/archive
mkdir -p $D
printf '    .intel_syntax noprefix\n    .text\n    .globl never_used\nnever_used:\n    ret\n' > $D/junk.s
llvm-mc -filetype=obj -triple=x86_64-linux-gnu $D/junk.s -o $D/junk.o
rm -f $D/libtl.a
ar rcs $D/libtl.a ../zig-out/lib/rt.o $D/junk.o
echo "== ar t"
ar t $D/libtl.a
printf 'print(7);\n' > $D/one.tl
../zig-out/bin/zc $D/one.tl > $D/one.s
llvm-mc -filetype=obj -triple=x86_64-linux-gnu $D/one.s -o $D/one.o
ld -Map=$D/one.map -o $D/one $D/one.o $D/libtl.a
echo "== the linker map: which members were pulled in"
grep -A2 '^Archive member' $D/one.map | grep -v '^$'
echo "== is never_used in the executable?"
nm $D/one | grep -c never_used || true
