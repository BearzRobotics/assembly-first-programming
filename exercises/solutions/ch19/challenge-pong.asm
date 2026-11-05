; pong.asm: pong(n) = n + ping(n-1), pong(0) = 0.   Calls a function in the OTHER file, which calls back into this one.
default rel
global pong
extern ping
section .text
pong:
    xor   eax, eax
    test  edi, edi
    jz    .done
    push  rbx                       ; callee-saved: keep n across the call (also aligns rsp)
    mov   ebx, edi
    dec   edi
    call  ping
    add   eax, ebx
    pop   rbx
.done:
    ret
