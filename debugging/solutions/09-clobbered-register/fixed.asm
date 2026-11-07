# fixed.asm - say_tick no longer touches rbx (a callee-saved register).
# Build: make    Run: ./broken
.intel_syntax noprefix

.globl _start

.data
tick:   .ascii "tick\n"
.equ tick_len, . - tick

.text

# say_tick: print "tick\n"
say_tick:
    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset tick
    mov   edx, offset tick_len
    syscall
    ret

_start:
    xor   ebx, ebx                  # ebx = how many ticks so far
.L_start_again:
    call  say_tick
    inc   ebx
    cmp   ebx, 3
    jb    .L_start_again

    mov   eax, 60
    xor   edi, edi
    syscall
