#!/bin/sh
# compare.sh - the same one-line program on five runtimes: stripped size in bytes, system calls made, and the output.
# Everything runs with an EMPTY environment: the number of system calls of a program on Zig's start-up code depends on how big its
# environment is (see envcost.sh).
printf '%-16s %8s %9s  %s\n' program 'bytes' 'syscalls' output
for f in out/cmp/hello_c out/cmp/hello_c_static out/cmp/hello_zig out/cmp/hello_zig_libc out/cmp/hello_rt; do
  size=$(stat -c %s "$f")
  calls=$(env -i PATH="$PATH" ../01-what-is-systems-programming/trace.sh count "$f")
  printf '%-16s %8s %9s  %s\n' "$(basename "$f")" "$size" "$calls" "$(env -i "$f")"
done
