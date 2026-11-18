# broken.asm - asks for a name (up to 8 characters), then prints the character's level.
# With a short name it works. With a long name the LEVEL changes by itself. Find out why.
# Build: make    Run: ./broken        Try: printf 'Mira\n' | ./broken   and   printf 'Bartholomew\n' | ./broken
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr ask, "Name: "
defstr lvl, "Level: "
defstr nl, "\n"
name:   .fill 8, 1, 0               # room for 8 characters
level:  .byte 1                     # the variable stored right after the name

.text
_start:
    say   ask

    xor   eax, eax                  # read(0, name, 64)
    xor   edi, edi
    mov   rsi, offset name
    mov   edx, 64
    syscall
    mov   r12, rax                  # bytes read, including the newline

    say   lvl
    movzx edi, byte ptr [rip + level]
    call  write_num
    say   nl

    mov   eax, 60
    xor   edi, edi
    syscall
