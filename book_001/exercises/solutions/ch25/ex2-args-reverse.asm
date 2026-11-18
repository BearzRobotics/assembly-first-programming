# ex2: print the command-line arguments in reverse order, one per line, with puts.
.intel_syntax noprefix
.text
.globl main
main:                               # edi = argc, rsi = argv
    push  rbx
    push  r12                       # two pushes + the return address = 24: rsp is 8 (mod 16)...
    sub   rsp, 8                    # ...so 8 more makes it a multiple of 16 for the calls
    mov   r12, rsi                  # argv survives the calls in a callee-saved register
    mov   ebx, edi                  # i = argc
.Lmain_next:
    dec   ebx                       # i = i - 1  (argv[argc-1] is the last argument)
    js    .Lmain_done               # went below zero: finished
    mov   rdi, [r12 + rbx*8]
    call  puts@PLT
    jmp   .Lmain_next
.Lmain_done:
    xor   eax, eax
    add   rsp, 8
    pop   r12
    pop   rbx
    ret
