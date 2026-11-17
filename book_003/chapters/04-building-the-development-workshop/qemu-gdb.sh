#!/bin/bash
# qemu-gdb.sh IMAGE - start QEMU halted (-S) with a GDB server on 127.0.0.1:19101, attach gdb, print where the processor starts, and stop QEMU.
img=${1:?usage: qemu-gdb.sh IMAGE}
port=19101
qemu-system-x86_64 -display none -serial none -no-reboot -S -gdb tcp:127.0.0.1:$port -drive format=raw,file="$img",snapshot=on 2>/dev/null &
qpid=$!
trap 'kill $qpid 2>/dev/null; wait $qpid 2>/dev/null' EXIT
for _ in $(seq 1 50); do (exec 3<>/dev/tcp/127.0.0.1/$port) 2>/dev/null && break; sleep 0.1; done
gdb -q -batch -ex 'set debuginfod enabled off' -ex "target remote 127.0.0.1:$port" \
    -ex 'printf "cs = %#x, rip = %#x\n", $cs, $rip' -ex 'stepi' -ex 'printf "after one instruction: rip = %#x\n", $rip' 2>&1 | grep -E '^(cs =|after)'
