# ex3: srand(42), then print five dice rolls rand() % 6 + 1 with printf.  The same calls in C give the same numbers.
.intel_syntax noprefix
.section .rodata
fmt: .asciz "%d "
nl:  .asciz "\n"
.text
.globl main
main:
    push  rbx
    mov   edi, 42                   # one push + the return address = 16: rsp is already a multiple of 16
    call  srand@PLT
    mov   ebx, 5
.Lmain_roll:
    call  rand@PLT                  # int rand(void): 0 .. RAND_MAX
    xor   edx, edx
    mov   ecx, 6
    div   ecx                       # edx = eax % 6
    lea   esi, [rdx + 1]
    lea   rdi, [rip + fmt]
    xor   eax, eax
    call  printf@PLT
    dec   ebx
    jnz   .Lmain_roll
    lea   rdi, [rip + nl]
    xor   eax, eax
    call  printf@PLT
    xor   eax, eax
    pop   rbx
    ret
