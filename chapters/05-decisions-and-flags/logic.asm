# logic.asm - bitwise operations; inspect the results in GDB.
# Build: make    Debug: gdb ./logic
.intel_syntax noprefix

.globl _start

.text
_start:
    mov   eax, 0b11001100       # 204
    and   eax, 0x0F             # keep only the low 4 bits      -> 0b00001100
    mov   ebx, 0b11001100
    or    ebx, 0x0F             # force the low 4 bits to 1     -> 0b11001111
    mov   ecx, 0b11001100
    xor   ecx, 0xFF             # flip the low 8 bits           -> 0b00110011
    mov   edx, 0b11001100
    not   dl                    # flip all 8 bits of dl         -> 0b00110011
    mov   esi, 7
    test  esi, 1                # and, but throw the result away; only flags are set
    jz    .L_start_even
    mov   edi, 1                # odd
    jmp   .L_start_done
.L_start_even:
    xor   edi, edi              # even
.L_start_done:
    mov   eax, 60               # exit(edi): 1 if esi was odd
    syscall
