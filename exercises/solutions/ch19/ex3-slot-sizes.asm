# ex3-slot-sizes.asm - Chapter 19, guided exercise 3: what slot sizes does pool_init accept, and what does it make of them?
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "pool.inc"

.data
defstr m_size, "size "
defstr m_arrow, " -> "
defstr m_slot, "slots of "
defstr m_bytes, " bytes\n"
defstr m_refused, "refused\n"
sizes: .long 1, 2, 3, 4, 5, 8, 9, 16, 65536, 65537, 0

.bss
pool: .skip pool_size

.text
_start:
    lea   r12, [rip + sizes]
.L_start_next:
    mov   ebx, [r12]
    test  ebx, ebx
    jz    .L_start_exit
    say   m_size
    mov   edi, ebx
    call  write_num
    say   m_arrow
    lea   rdi, [rip + pool]
    mov   esi, ebx
    mov   edx, 2
    call  pool_init
    test  rax, rax
    jnz   .L_start_refused
    say   m_slot
    mov   edi, [rip + pool + pool.elem]
    call  write_num
    say   m_bytes
    lea   rdi, [rip + pool]
    call  pool_destroy
    jmp   .L_start_advance
.L_start_refused:
    say   m_refused
.L_start_advance:
    add   r12, 4
    jmp   .L_start_next
.L_start_exit:
    xor   edi, edi
    mov   eax, 60
    syscall
