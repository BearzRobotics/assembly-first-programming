; bias.asm - why "random byte mod 10" is not a fair die.
; Count how often each result 0..5 occurs over ALL 256 possible byte values. No randomness is needed:
; if every byte value is equally likely, these counts ARE the probabilities (times 256).
; Build: make    Run: ./bias
default rel
global _start
%include "io.inc"

section .data
defstr h1,    "byte mod 10, over all 256 byte values:", 10
defstr h2,    "byte mod 10, but only bytes below 252 (a multiple of 10) accepted:", 10
defstr lbl,   "  result "
defstr colon, ": "
defstr nl,    10

section .bss
counts: resd 10

section .text

; tally(edi = limit): count[b mod 10] += 1 for every b in 0 .. limit-1
tally:
    xor   ecx, ecx
.zero:
    mov   dword [counts + rcx*4], 0
    inc   ecx
    cmp   ecx, 10
    jb    .zero
    xor   esi, esi                   ; b
    mov   r8d, 10
.next:
    mov   eax, esi
    xor   edx, edx
    div   r8d                        ; edx = b mod 10
    inc   dword [counts + rdx*4]
    inc   esi
    cmp   esi, edi
    jb    .next
    ret

; show(): print the six counts
show:
    push  r12
    sub   rsp, 8
    xor   r12d, r12d
.row:
    say   lbl
    mov   edi, r12d
    call  write_num
    say   colon
    mov   edi, [counts + r12*4]
    call  write_num
    say   nl
    inc   r12d
    cmp   r12d, 10
    jb    .row
    add   rsp, 8
    pop   r12
    ret

_start:
    say   h1
    mov   edi, 256
    call  tally
    call  show
    say   h2
    mov   edi, 250
    call  tally
    call  show
    mov   eax, 60
    xor   edi, edi
    syscall
