# Exercise 2: crash.asm with the bug fixed. The pointer must be the ADDRESS OF THE TABLE (lea), and the index must be
# inside it (0, 1, or 2): here we store 99 into table[2], then exit with table[2] as the status.
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g ex2-crash-fixed.asm -o x.o && ld -o x x.o
.intel_syntax noprefix

.globl _start

.data
table: .long 10, 20, 30

.text
_start:
    mov   edi, 2                    # the last valid index of a three-element table
    lea   rax, [rip + table]        # the address of table (was: a made-up constant that points at nothing)
    mov   dword ptr [rax + rdi*4], 99
    mov   edi, [rax + rdi*4]        # exit status = table[2], which is now 99
    mov   eax, 60
    syscall
