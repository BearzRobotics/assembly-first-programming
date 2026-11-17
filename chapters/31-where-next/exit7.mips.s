# exit7 for 32-bit MIPS Linux (o32): the system call number goes in $v0, arguments in $a0.., and "syscall" enters the kernel. exit = 4001.
.set noreorder
.globl __start
.text
__start:
    li    $a0, 7
    li    $v0, 4001
    syscall
    nop
