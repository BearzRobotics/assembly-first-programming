# random.asm - two sources of real randomness: the kernel (getrandom) and the CPU (rdrand).
# Each run prints different numbers.  Build: make    Run: ./random
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr h1, "getrandom (system call 318), three 32-bit values:\n"
defstr h2, "rdrand (a CPU instruction), three 32-bit values:\n"
defstr nl, "\n"
defstr indent, "  "
defstr fail, "rdrand did not return a value after 10 tries\n"

.bss
buf:    .skip 12                     # three 4-byte values

.text
_start:
    say   h1
    mov   eax, 318                   # getrandom(buf, 12, 0)
    mov   rdi, offset buf
    mov   esi, 12
    xor   edx, edx
    syscall                          # rax = bytes stored (12), or a negative error number
    cmp   rax, 12
    jne   .L_start_syscall_failed

    xor   r12d, r12d
.L_start_print_sys:
    say   indent
    mov   edi, [buf + r12*4]
    call  write_num
    say   nl
    inc   r12d
    cmp   r12d, 3
    jb    .L_start_print_sys

    say   h2
    xor   r12d, r12d
.L_start_print_hw:
    mov   r13d, 10                   # at most 10 attempts per value
.L_start_try:
    rdrand eax                       # CF = 1: eax holds a random value;  CF = 0: not available right now
    jc    .L_start_got
    dec   r13d
    jnz   .L_start_try
    say   fail
    jmp   .L_start_exit_fail
.L_start_got:
    mov   r14d, eax                  # keep the value: say clobbers rdi and rax
    say   indent
    mov   edi, r14d
    call  write_num
    say   nl
    inc   r12d
    cmp   r12d, 3
    jb    .L_start_print_hw

    mov   eax, 60
    xor   edi, edi
    syscall
.L_start_syscall_failed:
.L_start_exit_fail:
    mov   eax, 60
    mov   edi, 1
    syscall
