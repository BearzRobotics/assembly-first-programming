; uniform_test.asm - print five rng_uniform values for several n, after rng_seed(7).
; The expected output (uniform_test.expected) was produced by an independent Python model, not by this program.
; Build: make    Run: ./uniform_test | diff - uniform_test.expected
default rel
global _start
%include "io.inc"
%include "random.inc"

section .data
ns:     dd 1, 2, 3, 6, 100, 2147483649, 4294967295, 0      ; n = 0 must return 0
NS_COUNT equ ($ - ns) / 4
defstr colon, ":"
defstr space1, " "
defstr nl,    10

section .text
_start:
    mov   edi, 7
    call  rng_seed
    xor   r12d, r12d                 ; which n
.next_n:
    mov   edi, [ns + r12*4]
    call  write_num
    say   colon
    xor   r13d, r13d                 ; which draw
.draw:
    say   space1
    mov   edi, [ns + r12*4]
    call  rng_uniform
    mov   edi, eax
    call  write_num
    inc   r13d
    cmp   r13d, 5
    jb    .draw
    say   nl
    inc   r12d
    cmp   r12d, NS_COUNT
    jb    .next_n
    mov   eax, 60
    xor   edi, edi
    syscall
