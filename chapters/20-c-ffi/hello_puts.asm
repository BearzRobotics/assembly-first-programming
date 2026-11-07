# hello_puts.asm: call the C library's puts() from assembly. The C runtime supplies _start; we supply main.
.intel_syntax noprefix

.section .rodata
msg: .asciz "Hello from assembly, printed by libc's puts"

.text
.globl main
main:                               # int main(void)
    push  rbp                       # on entry rsp is 8 below a 16-byte boundary (the call pushed 8 bytes);
    mov   rbp, rsp                  # this push makes it a multiple of 16 again, ready for our own calls
    lea   rdi, [rip + msg]          # puts(const char *s): the first argument is in rdi
    call  puts@PLT                  # @PLT: go through the procedure linkage table (the dynamic linker fills it in)
    xor   eax, eax                  # return 0 from main
    pop   rbp
    ret
