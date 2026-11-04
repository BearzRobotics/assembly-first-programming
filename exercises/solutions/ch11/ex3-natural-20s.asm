; Exercise 3: roll a d20 2000 times (seed 99) and count the natural 20s.  Expect about 2000/20 = 100.
default rel
global _start
%include "io.inc"
%include "random.inc"
section .data
defstr msg, "natural 20s in 2000 rolls: "
defstr nl, 10
section .text
_start:
    mov   edi, 99
    call  rng_seed
    xor   r12d, r12d                 ; rolls so far
    xor   r13d, r13d                 ; natural 20s
.roll:
    mov   edi, 1
    mov   esi, 20
    call  roll_dice                  ; one d20
    cmp   eax, 20
    jne   .not20
    inc   r13d
.not20:
    inc   r12d
    cmp   r12d, 2000
    jb    .roll
    say   msg
    mov   edi, r13d
    call  write_num
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
