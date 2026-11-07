# args.asm: main(argc, argv). The C runtime has already parsed the stack that Chapter 10 walked by hand.
.intel_syntax noprefix

.section .rodata
fmt: .asciz "argument %d is %s\n"

.text
.globl main
main:                               # int main(int argc, char **argv):  edi = argc, rsi = argv
    push  rbp
    mov   rbp, rsp
    push  rbx                       # callee-saved registers we will use...
    push  r12
    push  r13
    sub   rsp, 8                    # ...and 8 more bytes: 3 pushes + rbp + the return address = 40 bytes, so pad to 48
    mov   r12d, edi                 # argc
    mov   r13, rsi                  # argv
    xor   ebx, ebx                  # i = 0
.Lmain_next:
    cmp   ebx, r12d
    jge   .Lmain_done
    lea   rdi, [rip + fmt]
    mov   esi, ebx                  # printf's 2nd argument: i
    mov   rdx, [r13 + rbx*8]        # 3rd: argv[i]
    xor   eax, eax
    call  printf@PLT
    inc   ebx
    jmp   .Lmain_next
.Lmain_done:
    xor   eax, eax
    add   rsp, 8
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret
