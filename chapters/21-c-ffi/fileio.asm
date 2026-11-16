# fileio.asm: fopen / fprintf / fclose: the C library's buffered layer over open / write / close (Chapter 17).
.intel_syntax noprefix

.section .rodata
path: .asciz "fileio.out"
mode: .asciz "w"
fmt:  .asciz "line %d\n"

.text
.globl main
main:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    lea   rdi, [rip + path]         # FILE *fopen(const char *path, const char *mode)
    lea   rsi, [rip + mode]
    call  fopen@PLT
    test  rax, rax
    jz    .Lmain_fail               # NULL: the reason is in errno (perror would print it)
    mov   r12, rax                  # r12 = FILE *
    mov   ebx, 1
.Lmain_loop:
    mov   rdi, r12                  # fprintf(FILE *, const char *fmt, ...)
    lea   rsi, [rip + fmt]
    mov   edx, ebx
    xor   eax, eax
    call  fprintf@PLT
    inc   ebx
    cmp   ebx, 4
    jb    .Lmain_loop
    mov   rdi, r12
    call  fclose@PLT                # flushes the buffer: only now is anything written to the file
    xor   eax, eax
    jmp   .Lmain_out
.Lmain_fail:
    mov   eax, 1
.Lmain_out:
    pop   r12
    pop   rbx
    pop   rbp
    ret
