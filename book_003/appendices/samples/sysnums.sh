#!/bin/sh
# Prints "name number" for the same calls from the kernel's x86-64 header (asm/unistd_64.h).
H=/usr/include/x86_64-linux-gnu/asm/unistd_64.h
for n in read write open close mmap munmap clone fork execve exit_group socket epoll_wait openat getrandom pidfd_open io_uring_setup; do
  awk -v n="__NR_$n" '$2==n {print substr(n,6), $3}' $H
done
