# Exercise 3: recursive power(base = edi, exp = esi) -> eax = base ** exp
.intel_syntax noprefix

.globl _start
.text
power:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, 8                # keep rsp 16-aligned for the recursive call
    mov   eax, 1
    test  esi, esi
    jz    .Lpower_done          # base ** 0 = 1
    mov   ebx, edi              # remember base across the call
    dec   esi
    call  power                 # eax = base ** (exp-1)
    imul  eax, ebx
.Lpower_done:
    add   rsp, 8
    pop   rbx
    pop   rbp
    ret
_start:
    mov   edi, 3
    mov   esi, 5
    call  power                 # 243
    mov   edi, eax
    mov   eax, 60
    syscall
