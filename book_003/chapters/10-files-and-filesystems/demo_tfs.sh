#!/bin/sh
# Build out/demo.img the same way every time: fixed times, fixed contents. Usage: ./demo_tfs.sh
set -e
T=./zig-out/bin/tfs
mkdir -p out
rm -f out/demo.img
python3 -c "
import sys
sys.stdout.buffer.write(bytes((i*7+3)%251 for i in range(40000)))" > out/big.bin
printf 'hello, tree\n' > out/readme.txt
printf 'bravo bravo\n' > out/b.txt
$T mkfs --time 1700000000 out/demo.img 256 32 >/dev/null
$T mkdir --time 1700000001 out/demo.img /notes
$T put --time 1700000002 out/demo.img out/readme.txt /README
$T put --time 1700000003 out/demo.img out/b.txt /notes/b.txt
$T put --time 1700000004 out/demo.img out/big.bin /big.bin
