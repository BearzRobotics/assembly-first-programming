#!/bin/bash
# core.sh - take a core dump of a process that is alive but stuck, then read it after the process is gone.
# On this kind of system the kernel does not write core files into the working directory (core_pattern pipes them to a service), and
# `ulimit -c` is usually 0: gdb's `gcore` is the way to get one on demand.
cd "$(dirname "$0")" || exit 2
mkdir -p out && rm -f out/core.* out/block.fifo
mkfifo out/block.fifo
ATTACH=1 ./zig-out/bin/stall block <out/block.fifo 2>/dev/null &      # blocks in read(0): nobody has opened the other end for writing yet
pid=$!
exec 3>out/block.fifo                                           # now the read has an open writer, and still no data: it sleeps
for _ in $(seq 100); do [ "$(awk '{print $3}' /proc/$pid/stat 2>/dev/null)" = S ] && break; sleep 0.1; done
gdb -q -batch -p $pid -ex "gcore out/core.stall" >/dev/null 2>&1
kill -9 $pid; wait $pid 2>/dev/null; exec 3>&-
echo "core file written: $([ -s out/core.stall ] && echo yes || echo no)"
gdb -q -batch -c out/core.stall zig-out/bin/stall -ex 'set debuginfod enabled off' -ex 'bt 6' 2>&1 | grep -E '^#' | sed -E 's/^(#[0-9]+) +0x[0-9a-f]+ in /\1 /; s/ \(.*//' | awk '!seen[$0]++'
exit 0
