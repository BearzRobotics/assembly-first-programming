#!/bin/sh
# writecalls.sh MODE - how many write system calls does `perflab batch MODE` make on its output file? (strace counts them)
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT
strace -f -qq -e trace=write,writev -o "$D/t" ./zig-out/bin/perflab batch "$1" >/dev/null
echo "$1: $(grep -c -E '^[0-9]+ +(write|writev)\(3,' "$D/t") write calls for 100000 lines"
