#!/bin/sh
# the same C program built with five sets of flags; Zig's C compiler and a Zig program for comparison
set -e
D=out/variants
mkdir -p $D
gcc -O0 -no-pie -fno-pie -fno-stack-protector -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0 -Wl,-z,norelro -Wl,-z,execstack -o $D/weak c/hello.c 2>/dev/null
gcc -O1 -o $D/default c/hello.c
gcc -O2 -fPIE -pie -fstack-protector-all -D_FORTIFY_SOURCE=3 -Wl,-z,relro,-z,now -Wl,-z,noexecstack -o $D/hardened c/hello.c
zig cc -O2 -o $D/zigcc c/hello.c
cp zig-out/bin/bugs-safe $D/zigexe
