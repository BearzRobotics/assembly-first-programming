#!/bin/bash
# qemu_gdb.sh - run Chapter 18's kernel (page-fault scenario) under QEMU, attach gdb to QEMU's gdb stub (port 19971) and print the
# values the session reads, without paths.
cd "$(dirname "$0")" || exit 2
timeout 300 python3 -I ../18-interrupts-and-exceptions/gdb_session.py ../18-interrupts-and-exceptions/out/disk.img scenario=pf sessions/qemu_pf.gdb 19971 2>&1 \
  | grep -E '^(\$[0-9]+ =|trigger_pf|Breakpoint 1, )' | sed -E 's#\(frame=0x[0-9a-f]+\) at .*/([a-z]+\.zig):([0-9]+)#(frame=ADDR) at \1:\2#'
