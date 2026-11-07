# readname.asm: fgets reads a line (with its newline); strcspn finds where the newline is; printf greets.
# Compare with Chapter 10, where read_line did the same job on top of the read system call.
.intel_syntax noprefix

.set BUFSIZE, 64

.section .rodata
prompt: .asciz "Name: "
newline: .asciz "\n"
greet:  .asciz "Hello, %s! Your name has %zu characters.\n"
eofmsg: .asciz "no input\n"

.text
.globl main
main:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, BUFSIZE + 8          # BUFSIZE bytes of buffer; the +8 keeps rsp a multiple of 16 (see the text)

    lea   rdi, [rip + prompt]
    xor   eax, eax
    call  printf@PLT

    mov   rdi, rsp                  # fgets(char *buf, int size, FILE *stream)
    mov   esi, BUFSIZE
    mov   rax, [rip + stdin@GOTPCREL]   # stdin is a variable in libc holding a FILE*; the GOT holds its address
    mov   rdx, [rax]                    # so two loads: the address of the variable, then its value
    call  fgets@PLT
    test  rax, rax                  # fgets returns NULL at end of input or on error
    jz    .Lmain_eof

    mov   rdi, rsp                  # strcspn(buf, "\n") = index of the first newline, or the length if none
    lea   rsi, [rip + newline]
    call  strcspn@PLT
    mov   rbx, rax
    mov   byte ptr [rsp + rbx], 0   # cut the string at that index

    lea   rdi, [rip + greet]
    mov   rsi, rsp
    mov   rdx, rbx
    xor   eax, eax
    call  printf@PLT
    xor   eax, eax
    jmp   .Lmain_out
.Lmain_eof:
    lea   rdi, [rip + eofmsg]
    xor   eax, eax
    call  printf@PLT
    mov   eax, 1
.Lmain_out:
    add   rsp, BUFSIZE + 8
    pop   rbx
    pop   rbp
    ret
