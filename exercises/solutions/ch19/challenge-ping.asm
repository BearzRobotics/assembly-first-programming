# ping.asm: ping(n) = n + pong(n-1), ping(0) = 0.   Calls a function in the OTHER file, which calls back into this one.
.intel_syntax noprefix

.globl ping
.extern pong
.text
ping:
    xor   eax, eax
    test  edi, edi
    jz    .Lping_done
    push  rbx                       # callee-saved: keep n across the call (also aligns rsp)
    mov   ebx, edi
    dec   edi
    call  pong
    add   eax, ebx
    pop   rbx
.Lping_done:
    ret
