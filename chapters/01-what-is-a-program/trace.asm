# trace.asm - the four-instruction program traced by hand in Chapter 1.
# You do not need to understand the syntax yet: Chapters 2 and 4 explain it.
# After Chapter 2 you can build and run it:   make && ./trace; echo $?     (prints 5)
.intel_syntax noprefix

.globl _start

.text
_start:
    mov rax, 2              # put the number 2 in the register called rax
    mov rbx, 3              # put the number 3 in the register called rbx
    add rax, rbx            # add: rax = rax + rbx
    mov rdi, rax            # copy rax into rdi: the exit status that the kernel reads
    mov rax, 60             # "which request?": 60 = exit
    syscall                 # hand control to the kernel
