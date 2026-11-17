#!/bin/bash
# syscall-table.sh - print "NUMBER NAME" for every x86-64 Linux system call, from the kernel header the C library was built against.
grep -E '^#define __NR_[a-z0-9_]+ [0-9]+' /usr/include/x86_64-linux-gnu/asm/unistd_64.h | sed -E 's/^#define __NR_([a-z0-9_]+) ([0-9]+)/\2 \1/' | sort -n
