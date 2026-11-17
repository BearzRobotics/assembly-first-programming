#!/bin/bash
# vg.sh SCENARIO - run `fault SCENARIO` (a baseline-CPU build) under valgrind and print the lines that name the invalid access.
cd "$(dirname "$0")" || exit 2
valgrind -q ./out/vg/bin/fault "$1" 2>&1 | grep -E '^==[0-9]+== (Invalid|   at )' | sed -E 's/==[0-9]+==/==PID==/; s/0x[0-9A-Fa-f]+: //' | head -4
