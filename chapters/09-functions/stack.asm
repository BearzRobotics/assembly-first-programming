# stack.asm - watch the stack in GDB: push/pop, and what call/ret do.
# Build: make    Debug: gdb ./stack
.intel_syntax noprefix

.globl _start

.text
_start:
    mov   rax, 111
    mov   rbx, 222
    push  rax                   # rsp -= 8; [rsp] = 111
    push  rbx                   # rsp -= 8; [rsp] = 222
    pop   rcx                   # rcx = 222; rsp += 8   (last in, first out)
    pop   rdx                   # rdx = 111; rsp += 8

    call  show_return           # pushes the return address, then jumps
after_call:                     # <- the return address points here
    mov   eax, 60
    xor   edi, edi
    syscall

show_return:
    ret                         # pops the return address into rip
