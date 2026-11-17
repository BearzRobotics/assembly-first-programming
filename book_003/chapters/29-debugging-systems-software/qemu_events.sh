#!/bin/bash
# qemu_events.sh SCENARIO - the exceptions QEMU itself logged (-d int) while Chapter 18's kernel ran SCENARIO, next to the kernel's own report.
cd "$(dirname "$0")" || exit 2
timeout 300 python3 -I qemu_trace.py "$1"
