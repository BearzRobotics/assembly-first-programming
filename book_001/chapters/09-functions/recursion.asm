# recursion.asm - a function that calls itself. Every call gets its own stack frame.
# factorial(n) = n * factorial(n-1), factorial(0) = 1.   Exit status = factorial(5) = 120.
# Build: make    Debug: gdb ./recursion  (break at the base case and type bt)
.intel_syntax noprefix

.globl _start

.text

# factorial(edi = n)  ->  eax = n!
factorial:
    push  rbp                       # standard prologue: save the caller's frame pointer,
    mov   rbp, rsp                  # and set up ours
    push  rbx                       # rbx will hold n across the recursive call
    sub   rsp, 8                    # alignment: entry rsp+8 is a multiple of 16; push rbp, push rbx, sub 8 keep it that way

    mov   eax, 1
    test  edi, edi
    jz    .Lfactorial_base          # factorial(0) = 1

    mov   ebx, edi                  # remember n
    dec   edi
    call  factorial                 # eax = factorial(n-1)
    imul  eax, ebx                  # eax = n * factorial(n-1)
.Lfactorial_base:
    add   rsp, 8
    pop   rbx
    pop   rbp                       # standard epilogue
    ret

_start:
    mov   edi, 5
    call  factorial
    mov   edi, eax
    mov   eax, 60
    syscall
