#!/bin/bash
# attach.sh denied|allowed - try to attach a debugger to a running program that this shell started in the background.
#   denied   the program does nothing special: with kernel.yama.ptrace_scope = 1 only a parent may attach, and gdb is not our parent
#   allowed  the program was started with ATTACH=1 and asked the kernel (prctl PR_SET_PTRACER) to allow it
cd "$(dirname "$0")" || exit 2
mkdir -p out && rm -f out/attach.fifo && mkfifo out/attach.fifo
case $1 in denied) env=() ;; allowed) env=(ATTACH=1) ;; *) echo "usage: attach.sh denied|allowed"; exit 2 ;; esac
env "${env[@]}" ./zig-out/bin/stall block <out/attach.fifo 2>/dev/null &
pid=$!
exec 3>out/attach.fifo
for _ in $(seq 100); do [ "$(awk '{print $3}' /proc/$pid/stat 2>/dev/null)" = S ] && break; sleep 0.1; done
echo "yama ptrace_scope: $(cat /proc/sys/kernel/yama/ptrace_scope)"
g=$(gdb -q -batch -p $pid -ex 'set debuginfod enabled off' 2>&1)
if grep -q 'Could not attach to process' <<<"$g"; then echo "gdb:    attach refused (\"Could not attach to process\", with a pointer to yama/ptrace_scope)"; else echo "gdb:    attached"; fi
t=$(timeout 5 strace -p $pid 2>&1 | head -3)
if grep -q 'Operation not permitted' <<<"$t"; then echo "strace: attach refused (PTRACE_SEIZE: Operation not permitted)"; else echo "strace: attached"; fi
kill -9 $pid 2>/dev/null; wait $pid 2>/dev/null; exec 3>&-
exit 0
