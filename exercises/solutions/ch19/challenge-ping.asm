; ping.asm: ping(n) = n + pong(n-1), ping(0) = 0.   Calls a function in the OTHER file, which calls back into this one.
default rel
global ping
extern pong
section .text
ping:
    xor   eax, eax
    test  edi, edi
    jz    .done
    push  rbx                       ; callee-saved: keep n across the call (also aligns rsp)
    mov   ebx, edi
    dec   edi
    call  pong
    add   eax, ebx
    pop   rbx
.done:
    ret
