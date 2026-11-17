# hist.asm - read one line of numbers (each 0..255), count them with count_u8, and draw the counting table as a histogram.
# This is the first half of a counting sort: the table IS the sorted data, in compressed form.
# Run: printf '3 3 4 6 6 6\n' | ./hist
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "sort.inc"
.include "numbers.inc"

.data
defstr m_bar, " | "
defstr m_sp, " "
defstr m_hash, "#"
defstr m_nl, "\n"
defstr m_bad, "numbers must be 0 to 255\n"

.bss
line:  .skip 65536
bytes: .skip MAXN
table: .skip 1024

.text
_start:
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
    mov   r12d, eax                 # n
    xor   ecx, ecx
.L_start_narrow:                    # copy the numbers into a byte array (and refuse anything above 255)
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
    xor   ebx, ebx                  # v: find the smallest and largest value that occurs
    mov   r13d, 256                 # r13 = smallest
    xor   r14d, r14d                # r14 = largest
.L_start_range:
    cmp   ebx, 256
    jae   .L_start_draw
    cmp   dword ptr [rip + table + rbx*4], 0
    je    .L_start_range_next
    cmp   ebx, r13d
    jae   .L_start_not_smaller
    mov   r13d, ebx
.L_start_not_smaller:
    mov   r14d, ebx
.L_start_range_next:
    inc   ebx
    jmp   .L_start_range
.L_start_draw:
    mov   ebx, r13d                 # one row for every value from the smallest to the largest (empty rows too)
.L_start_row:
    cmp   ebx, r14d
    ja    .L_start_exit
    cmp   r13d, 256
    jae   .L_start_exit             # nothing was counted
    mov   edi, ebx
    mov   esi, 3
    call  write_num_pad
    say   m_bar
    mov   r15d, [rip + table + rbx*4]
.L_start_hash:
    test  r15d, r15d
    jz    .L_start_after
    say   m_hash
    dec   r15d
    jmp   .L_start_hash
.L_start_after:
    say   m_sp
    mov   edi, [rip + table + rbx*4]
    call  write_num
    say   m_nl
    inc   ebx
    jmp   .L_start_row
.L_start_bad:
    say   m_bad
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
