@ exit7 for 32-bit ARM Linux (EABI): the system call number goes in r7, arguments in r0.., and "svc 0" enters the kernel. exit = 1.
.globl _start
.text
_start:
    mov   r0, #7
    mov   r7, #1
    svc   #0
