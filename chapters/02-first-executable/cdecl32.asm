# cdecl32.asm - OPTIONAL: the 32-bit function-call convention. Arguments are PUSHED on the stack (last one first),
# the result comes back in eax, and the caller removes the arguments afterwards.
# Computes add3(1, 2, 3) = 6 and exits with that status.   Build: make cdecl32     Run: ./cdecl32; echo $?
.intel_syntax noprefix

.globl _start

.text
# int add3(int a, int b, int c)
add3:
    push ebp                # prologue (a stack frame, as in Chapter 9)
    mov  ebp, esp
    mov  eax, [ebp + 8]     # a: the first argument is just above the saved ebp and the return address
    add  eax, [ebp + 12]    # b
    add  eax, [ebp + 16]    # c
    pop  ebp
    ret                     # result in eax

_start:
    push 3                  # arguments pushed in REVERSE order
    push 2
    push 1
    call add3               # return address pushed by call
    add  esp, 12            # the caller removes the three arguments (3 x 4 bytes)
    mov  ebx, eax           # exit status = the result
    mov  eax, 1             # exit (32-bit number)
    int  0x80
