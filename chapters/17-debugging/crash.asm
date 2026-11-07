# crash.asm - a program that crashes on purpose, for learning to read a crash and a CORE FILE.
# Build: make    Run: ./crash        With a core file:  (ulimit -c unlimited; ./crash) ; ls core*
# It stores to  table[3]  through a pointer that was never set up, so the store hits an address that is not mapped.
.intel_syntax noprefix

.globl _start

.data
table: .long 10, 20, 30

.text
_start:
    mov   edi, 3                    # an index one past the end of a three-element table
    mov   rax, 0x7ffff0000000       # a pointer to nowhere (it should have been the address of `table`)
    mov   [rax + rdi*4], edi        # the store that faults: SIGSEGV
    mov   eax, 60
    xor   edi, edi
    syscall
