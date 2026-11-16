# pong.asm: pong(n) = n + ping(n-1), pong(0) = 0.   Calls a function in the OTHER file, which calls back into this one.
.intel_syntax noprefix

.globl pong
.extern ping
.text
pong:
    xor   eax, eax
    test  edi, edi
    jz    .Lpong_done
    push  rbx                       # callee-saved: keep n across the call (also aligns rsp)
    mov   ebx, edi
    dec   edi
    call  ping
    add   eax, ebx
    pop   rbx
.Lpong_done:
    ret
