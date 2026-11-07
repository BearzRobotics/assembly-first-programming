# broken.asm - roll 3d6 once and print the result. It never finishes. Find out why.
# Build: make    Run: timeout 2 ./broken ; echo $?    (124 means "killed by timeout")
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "random.inc"

.data
defstr msg, "You rolled "
defstr nl, "\n"

.text
_start:
    mov   edi, 3
    mov   esi, 6
    call  roll_dice
    mov   r12d, eax
    say   msg
    mov   edi, r12d
    call  write_num
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
