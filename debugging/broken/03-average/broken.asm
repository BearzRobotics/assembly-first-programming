# broken.asm - should exit with the average of 200 and 100 (which is 150).
# Build: make    Run: ./broken; echo $?
.intel_syntax noprefix

.globl _start

.text
_start:
    mov al, 200
    mov bl, 100
    add al, bl              # sum
    shr al, 1               # divide by 2 (shift right one bit)
    movzx edi, al           # exit status = al
    mov eax, 60
    syscall
