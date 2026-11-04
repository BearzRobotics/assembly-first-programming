; broken.asm - should print "tick" three times. It prints it once. Find out why.
; Build: make    Run: ./broken
default rel
global _start

section .data
tick: db "tick", 10
tick_len: equ $ - tick

section .text

; say_tick: print "tick\n"
say_tick:
    mov   ebx, tick_len             ; ebx = how many bytes to write
    mov   eax, 1
    mov   edi, 1
    mov   rsi, tick
    mov   edx, ebx
    syscall
    ret

_start:
    xor   ebx, ebx                  ; ebx = how many ticks so far
.again:
    call  say_tick
    inc   ebx
    cmp   ebx, 3
    jb    .again

    mov   eax, 60
    xor   edi, edi
    syscall
