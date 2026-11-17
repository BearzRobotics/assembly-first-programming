# ex6-trim.asm - Chapter 19, guided exercise 6: ask the arena for the most you could need, write what you write, trim the rest back.
# fmt_u32(arena, n) -> rax = address of the digits, rdx = how many (the digits are in the arena: they live until it is reset).
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "arena.inc"

.data
defstr m_text, "text: "
defstr m_used, ", arena used: "
defstr m_nl, "\n"
numbers: .long 12345, 7, 4000000000, 0

.bss
arena: .skip arena_size

.text
# fmt_u32(rdi = arena, esi = number) -> rax = address of the digits, rdx = their count (0 if the arena was full)
fmt_u32:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    mov   esi, 10                   # a 32-bit number has at most 10 digits: ask for 10
    mov   edx, 1
    call  arena_alloc
    test  rax, rax
    jz    .Lfmt_u32_full
    mov   r13, rax                  # the start of the buffer
    lea   r8, [rax + 10]            # the digits are made backwards from the END of the buffer ...
    mov   r9, r8
    mov   eax, r12d
    mov   ecx, 10
.Lfmt_u32_digit:
    xor   edx, edx
    div   ecx
    add   dl, '0'
    dec   r8
    mov   [r8], dl
    test  eax, eax
    jnz   .Lfmt_u32_digit
    mov   rdi, r13                  # ... then slid to the START of the buffer (a forward copy: the ranges overlap only upwards)
    mov   rsi, r8
    mov   rcx, r9
    sub   rcx, r8
    mov   r12, rcx                  # the number of digits
    cld
    rep movsb
    mov   rdi, rbx
    mov   rsi, r13
    add   rsi, r12                  # the end of what we wrote
    call  arena_trim                # give back the other bytes
    mov   rax, r13
    mov   rdx, r12
    jmp   .Lfmt_u32_out
.Lfmt_u32_full:
    xor   edx, edx
.Lfmt_u32_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    lea   rdi, [rip + arena]
    mov   esi, 4096
    call  arena_init
    lea   r12, [rip + numbers]
.L_start_next:
    mov   esi, [r12]
    test  esi, esi
    jz    .L_start_exit
    lea   rdi, [rip + arena]
    call  fmt_u32
    mov   r13, rax
    mov   r14, rdx
    say   m_text
    mov   rdi, r13
    mov   rsi, r14
    call  write_buf
    say   m_used
    mov   edi, [rip + arena + arena.used]
    call  write_num
    say   m_nl
    add   r12, 4
    jmp   .L_start_next
.L_start_exit:
    xor   edi, edi
    mov   eax, 60
    syscall
