# ex5: what is rsp (mod 16) at the point where a function with k pushes would make a call?
# Each probe pushes k registers, records rsp & 15, pops them, and returns the number.
.intel_syntax noprefix
.section .rodata
fmt: .asciz "%d pushes: rsp mod 16 = %d\n"
.text
probe0:
    mov   eax, esp
    and   eax, 15
    ret
probe1:
    push  rbx
    mov   eax, esp
    and   eax, 15
    pop   rbx
    ret
probe2:
    push  rbx
    push  r12
    mov   eax, esp
    and   eax, 15
    pop   r12
    pop   rbx
    ret
probe3:
    push  rbx
    push  r12
    push  r13
    mov   eax, esp
    and   eax, 15
    pop   r13
    pop   r12
    pop   rbx
    ret
.globl main
main:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, 8                    # rbp, rbx, and 8 more: rsp is a multiple of 16 here
    lea   rax, [rip + probe0]
    call  rax
    lea   rdi, [rip + fmt]
    xor   esi, esi
    mov   edx, eax
    xor   eax, eax
    call  printf@PLT
    call  probe1
    lea   rdi, [rip + fmt]
    mov   esi, 1
    mov   edx, eax
    xor   eax, eax
    call  printf@PLT
    call  probe2
    lea   rdi, [rip + fmt]
    mov   esi, 2
    mov   edx, eax
    xor   eax, eax
    call  printf@PLT
    call  probe3
    lea   rdi, [rip + fmt]
    mov   esi, 3
    mov   edx, eax
    xor   eax, eax
    call  printf@PLT
    xor   eax, eax
    add   rsp, 8
    pop   rbx
    pop   rbp
    ret
