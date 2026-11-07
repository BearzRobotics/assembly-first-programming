# entry.asm - a program whose entry point is NOT called _start. Link it with:  ld -e begin -o entry entry.o
# Build: make entry          Run: ./entry; echo $?     (exit status 7)
.intel_syntax noprefix

.globl begin
.text
begin:
    mov   eax, 60
    mov   edi, 7
    syscall
