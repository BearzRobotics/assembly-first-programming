# arrays.asm - arrays of different element sizes; address = base + index * size.
# Build: make    Debug: gdb ./arrays
.intel_syntax noprefix

.globl _start

.data
bytes:  .byte 10, 20, 30                # 3 elements of 1 byte
words:  .word 1000, 2000, 3000          # 3 elements of 2 bytes
dwords: .long 100000, 200000, 300000    # 3 elements of 4 bytes
qwords: .quad 5000000000, 6000000000, 7000000000 # 3 elements of 8 bytes
.equ count, 3

.text
_start:
    xor   eax, eax                      # eax = sum of dwords
    xor   ebx, ebx                      # rbx = sum of qwords
    xor   ecx, ecx                      # index
.L_start_next:
    add   eax, [dwords + rcx*4]         # scale 4: each element is 4 bytes
    add   rbx, [qwords + rcx*8]         # scale 8: each element is 8 bytes
    inc   ecx
    cmp   ecx, offset count
    jb    .L_start_next

    mov   edi, ecx                      # exit status = count (3); results are in eax and rbx
    mov   eax, 60
    syscall
