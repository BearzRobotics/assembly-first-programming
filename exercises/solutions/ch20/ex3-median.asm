# ex3-median.asm - Chapter 20, guided exercise 3: the median of numbers 0..255 WITHOUT sorting them.
# Count the values (count_u8), then walk the counting table from 0 upwards until the running total passes the middle position.
# The median here is the LOWER median: the element at index (n - 1) / 2 of the sorted list (for n = 4, the second smallest).
# Build:  llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib -I ../../../chapters/20-sorting-and-bitsets ex3-median.asm -o m.o && ld -o m m.o
# Run:    printf '5 1 4 2 8 3\n' | ./m        prints  median 3
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "sort.inc"
.include "numbers.inc"

.data
defstr m_median, "median "
defstr m_none, "no numbers\n"
defstr m_bad, "numbers must be 0 to 255\n"
defstr m_nl, "\n"

.bss
line:  .skip 65536
bytes: .skip MAXN
table: .skip 1024

.text
_start:
.L_start_next:
    lea   rdi, [rip + line]
    mov   esi, 65536
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    lea   rdi, [rip + line]
    mov   rsi, rax
    call  parse_numbers
    test  eax, eax
    js    .L_start_bad
    jz    .L_start_empty
    mov   r12d, eax                 # n
    xor   ecx, ecx
.L_start_narrow:
    cmp   ecx, r12d
    jae   .L_start_count
    mov   eax, [rip + nums + rcx*4]
    cmp   eax, 255
    ja    .L_start_bad
    mov   [rip + bytes + rcx], al
    inc   ecx
    jmp   .L_start_narrow
.L_start_count:
    lea   rdi, [rip + bytes]
    mov   esi, r12d
    lea   rdx, [rip + table]
    call  count_u8
    lea   r13d, [r12 - 1]
    shr   r13d, 1                   # r13 = the index of the median in the sorted list
    xor   ebx, ebx                  # v: the value we are at
    xor   r14d, r14d                # r14 = how many values are below or equal to v so far
.L_start_walk:
    add   r14d, [rip + table + rbx*4]
    cmp   r14d, r13d
    ja    .L_start_found            # the running total has passed the median's index: v is the median
    inc   ebx
    jmp   .L_start_walk
.L_start_found:
    say   m_median
    mov   edi, ebx
    call  write_num
    say   m_nl
    jmp   .L_start_next
.L_start_empty:
    say   m_none
    jmp   .L_start_next
.L_start_bad:
    say   m_bad
    jmp   .L_start_next
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
