# Exercise 2: each array has its own automatically computed length.
# Build: make    Debug: gdb ./arrays
.intel_syntax noprefix

.globl _start

.data
bytes:  .byte 10, 20, 30                # 3 elements of 1 byte
words:  .word 1000, 2000, 3000          # 3 elements of 2 bytes
dwords: .long 100000, 200000, 300000, 400000  # now 4 elements
.equ dwords_count, (. - dwords) / 4           # the assembler counts for us: 16 bytes / 4 = 4
qwords: .quad 5000000000, 6000000000, 7000000000, 8000000000
.equ qwords_count, (. - qwords) / 8

.text
_start:
    xor   eax, eax                      # eax = sum of dwords
    xor   ebx, ebx                      # rbx = sum of qwords
    xor   ecx, ecx                      # index
.L_start_next:
    add   eax, [dwords + rcx*4]
    inc   ecx
    cmp   ecx, offset dwords_count
    jb    .L_start_next
    xor   ecx, ecx
.L_start_next2:
    add   rbx, [qwords + rcx*8]
    inc   ecx
    cmp   ecx, offset qwords_count
    jb    .L_start_next2

    mov   edi, ecx                      # exit status = count (3); results are in eax and rbx
    mov   eax, 60
    syscall
