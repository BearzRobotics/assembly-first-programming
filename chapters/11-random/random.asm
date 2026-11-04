; random.asm - two sources of real randomness: the kernel (getrandom) and the CPU (rdrand).
; Each run prints different numbers.  Build: make    Run: ./random
default rel
global _start
%include "io.inc"

section .data
defstr h1,   "getrandom (system call 318), three 32-bit values:", 10
defstr h2,   "rdrand (a CPU instruction), three 32-bit values:", 10
defstr nl,   10
defstr indent, "  "
defstr fail, "rdrand did not return a value after 10 tries", 10

section .bss
buf: resd 3                          ; three 4-byte values

section .text
_start:
    say   h1
    mov   eax, 318                   ; getrandom(buf, 12, 0)
    mov   rdi, buf
    mov   esi, 12
    xor   edx, edx
    syscall                          ; rax = bytes stored (12), or a negative error number
    cmp   rax, 12
    jne   .syscall_failed

    xor   r12d, r12d
.print_sys:
    say   indent
    mov   edi, [buf + r12*4]
    call  write_num
    say   nl
    inc   r12d
    cmp   r12d, 3
    jb    .print_sys

    say   h2
    xor   r12d, r12d
.print_hw:
    mov   r13d, 10                   ; at most 10 attempts per value
.try:
    rdrand eax                       ; CF = 1: eax holds a random value;  CF = 0: not available right now
    jc    .got
    dec   r13d
    jnz   .try
    say   fail
    jmp   .exit_fail
.got:
    mov   r14d, eax                  ; keep the value: say clobbers rdi and rax
    say   indent
    mov   edi, r14d
    call  write_num
    say   nl
    inc   r12d
    cmp   r12d, 3
    jb    .print_hw

    mov   eax, 60
    xor   edi, edi
    syscall
.syscall_failed:
.exit_fail:
    mov   eax, 60
    mov   edi, 1
    syscall
