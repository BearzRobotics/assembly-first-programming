#!/bin/bash
# raw_trace.sh SCENARIO - the first lines of the Debug build's own panic output, with only the machine-dependent parts blanked
# (thread id, addresses, absolute directory): what a panic really looks like before tidy.py shortens it.
cd "$(dirname "$0")" || exit 2
out=$( (./zig-out/bin/fault "$1" 2>&1) 2>/dev/null )
echo "$out" | head -5 | sed -E 's#^/[^ ]*/([A-Za-z_]+\.zig)#\1#; s/thread [0-9]+/thread N/; s/0x[0-9a-f]+/0xADDR/'
