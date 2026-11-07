# trap.asm - two ways for a program to stop itself on purpose.
#   ./trap       runs  int3  (the one-byte breakpoint instruction):  SIGTRAP; a debugger stops here, a bare run dies
#   ./trap x     runs  ud2   (guaranteed invalid instruction):       SIGILL
# Build: make    Run: ./trap; echo $?     ./trap x; echo $?
.intel_syntax noprefix

.globl _start

.text
_start:
    cmp   qword ptr [rsp], 1        # argc: just the program's name?
    ja    .L_start_ud2
    int3                            # a hard-coded breakpoint
    jmp   .L_start_exit
.L_start_ud2:
    ud2                             # an assertion that failed: this must never be reached
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
