#!/bin/sh
# envcost.sh - system calls of hello_zig (Zig's start-up code) and hello_rt (ours) as the environment grows from 0 to 200 variables.
printf '%-10s %10s %14s %10s\n' variables hello_zig 'mmap+munmap' hello_rt
for n in 0 200; do
  vars=$(i=0; while [ $i -lt $n ]; do i=$((i+1)); printf 'V%d=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx ' $i; done)
  zig=$(env -i PATH="$PATH" $vars ../01-what-is-systems-programming/trace.sh count out/cmp/hello_zig)
  maps=$(env -i PATH="$PATH" $vars ../01-what-is-systems-programming/trace.sh names out/cmp/hello_zig | grep -c '^m.*map$')
  rt=$(env -i PATH="$PATH" $vars ../01-what-is-systems-programming/trace.sh count out/cmp/hello_rt)
  printf '%-10s %10s %14s %10s\n' "$n" "$zig" "$maps" "$rt"
done
