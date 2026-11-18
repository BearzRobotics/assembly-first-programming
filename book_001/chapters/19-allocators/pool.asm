# pool.asm - a command-line driver for the POOL allocator with generational handles (lib/pool.inc).
# A pool of 16-byte slots (ELEM can be changed with --defsym), starting with 4 slots; it doubles when it is full.
# Each live slot holds one number (the first four bytes). A handle is printed as INDEX:GENERATION. Commands, one per line:
#   n V      allocate a slot, store V in it; prints the handle
#   g I G    get: look up the handle I:G; prints the number in the slot, or "stale"
#   f I G    free the handle I:G; prints "freed", or "stale" (a double free is caught)
#   p        print the pool: the slots, their generations, and the free list
#   s        status: slots in use, capacity, how many mmap calls the pool has made
# Build: make    Run: printf 'n 10\nn 20\nf 0 1\np\n' | ./pool
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "pool.inc"

.ifndef ELEM
.equ ELEM, 16
.endif

.data
defstr m_handle, "handle "
defstr m_value, "value "
defstr m_stale, "stale\n"
defstr m_freed, "freed\n"
defstr m_slots, "slots: "
defstr m_gens, "gens: "
defstr m_free, "free: "
defstr m_arrow, " -> "
defstr m_end, "end"
defstr m_none, "(none)"
defstr m_open, "["
defstr m_close, "]"
defstr m_dot, "[.]"
defstr m_space, " "
defstr m_colon, ":"
defstr m_live, " in use of "
defstr m_slotsmaps, " slots, mmap calls "
defstr m_unknown, "unknown command\n"
defstr m_fatal, "could not make the pool\n"
defstr m_oom, "out of memory\n"
defstr m_nl, "\n"

.bss
pool:   .skip pool_size
line:   .skip 64
args:   .skip 16

.text
# parse_args(rsi = length of the line) -> eax = how many numbers follow the command letter (stored in args), or -1
parse_args:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    lea   r14, [rip + line]
    mov   r13, rsi
    xor   ebx, ebx
    cmp   r13, 1
    je    .Lparse_args_ok
    cmp   byte ptr [r14 + 1], ' '
    jne   .Lparse_args_bad
    mov   r12, 2
.Lparse_args_token:
    mov   r15, r12
.Lparse_args_scan:
    cmp   r15, r13
    jae   .Lparse_args_have
    cmp   byte ptr [r14 + r15], ' '
    je    .Lparse_args_have
    inc   r15
    jmp   .Lparse_args_scan
.Lparse_args_have:
    cmp   ebx, 3
    jae   .Lparse_args_bad
    lea   rdi, [r14 + r12]
    mov   rsi, r15
    sub   rsi, r12
    call  parse_uint
    test  edx, edx
    jnz   .Lparse_args_bad
    lea   rcx, [rip + args]
    mov   [rcx + rbx*4], eax
    inc   ebx
    cmp   r15, r13
    jae   .Lparse_args_ok
    lea   r12, [r15 + 1]
    jmp   .Lparse_args_token
.Lparse_args_ok:
    mov   eax, ebx
    jmp   .Lparse_args_out
.Lparse_args_bad:
    mov   eax, -1
.Lparse_args_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# make_handle(edi = index, esi = generation) -> rax = the 64-bit handle
make_handle:
    mov   eax, esi
    shl   rax, 32
    mov   edi, edi
    or    rax, rdi
    ret

# print_pool(): the three lines of the "p" command
print_pool:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    say   m_slots
    xor   ebx, ebx
.Lprint_pool_slot:
    cmp   ebx, [rip + pool + pool.cap]
    jae   .Lprint_pool_gens
    mov   rax, [rip + pool + pool.gens]
    test  byte ptr [rax + rbx*4], 1
    jz    .Lprint_pool_empty        # an even generation: the slot is free
    say   m_open
    mov   ecx, [rip + pool + pool.elem]
    imul  rcx, rbx
    add   rcx, [rip + pool + pool.slots]
    mov   edi, [rcx]
    call  write_num
    say   m_close
    jmp   .Lprint_pool_next
.Lprint_pool_empty:
    say   m_dot
.Lprint_pool_next:
    inc   ebx
    jmp   .Lprint_pool_slot
.Lprint_pool_gens:
    say   m_nl
    say   m_gens
    xor   ebx, ebx
.Lprint_pool_gen:
    cmp   ebx, [rip + pool + pool.cap]
    jae   .Lprint_pool_free
    test  ebx, ebx
    jz    .Lprint_pool_gennum
    say   m_space
.Lprint_pool_gennum:
    mov   rax, [rip + pool + pool.gens]
    mov   edi, [rax + rbx*4]
    call  write_num
    inc   ebx
    jmp   .Lprint_pool_gen
.Lprint_pool_free:
    say   m_nl
    say   m_free
    mov   ebx, [rip + pool + pool.free]
    cmp   ebx, POOL_NONE
    jne   .Lprint_pool_chain
    say   m_none
    jmp   .Lprint_pool_done
.Lprint_pool_chain:
    mov   edi, ebx
    call  write_num
    say   m_arrow
    mov   ecx, [rip + pool + pool.elem]
    imul  rcx, rbx
    add   rcx, [rip + pool + pool.slots]
    mov   ebx, [rcx]                # the link inside the free slot
    cmp   ebx, POOL_NONE
    jne   .Lprint_pool_chain
    say   m_end
.Lprint_pool_done:
    say   m_nl
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    lea   rdi, [rip + pool]
    mov   esi, ELEM
    mov   edx, 4
    call  pool_init
    test  rax, rax
    jz    .L_start_read
    say   m_fatal
    mov   edi, 1
    mov   eax, 60
    syscall
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  edx, edx
    jnz   .L_start_unknown
    test  rax, rax
    jz    .L_start_unknown
    mov   r12, rax
    movzx ebx, byte ptr [rip + line]
    mov   rsi, r12
    call  parse_args
    cmp   eax, -1
    je    .L_start_unknown
    mov   r13d, eax
    cmp   bl, 'n'
    je    .L_start_new
    cmp   bl, 'g'
    je    .L_start_get
    cmp   bl, 'f'
    je    .L_start_freeit
    cmp   bl, 'p'
    je    .L_start_print
    cmp   bl, 's'
    je    .L_start_status
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read

.L_start_new:
    cmp   r13d, 1
    jne   .L_start_unknown
    lea   rdi, [rip + pool]
    call  pool_alloc
    test  rax, rax
    jz    .L_start_oom
    mov   r12, rax
    mov   ecx, [rip + args]
    mov   [rdx], ecx                # the slot's first four bytes hold the number
    say   m_handle
    mov   edi, r12d
    call  write_num
    say   m_colon
    mov   rdi, r12
    shr   rdi, 32
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_oom:
    say   m_oom
    jmp   .L_start_read

.L_start_get:
    cmp   r13d, 2
    jne   .L_start_unknown
    mov   edi, [rip + args]
    mov   esi, [rip + args + 4]
    call  make_handle
    lea   rdi, [rip + pool]
    mov   rsi, rax
    call  pool_get
    test  rax, rax
    jz    .L_start_isstale
    mov   r12d, [rax]
    say   m_value
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_isstale:
    say   m_stale
    jmp   .L_start_read

.L_start_freeit:
    cmp   r13d, 2
    jne   .L_start_unknown
    mov   edi, [rip + args]
    mov   esi, [rip + args + 4]
    call  make_handle
    lea   rdi, [rip + pool]
    mov   rsi, rax
    call  pool_free
    test  eax, eax
    jz    .L_start_isstale
    say   m_freed
    jmp   .L_start_read

.L_start_print:
    test  r13d, r13d
    jnz   .L_start_unknown
    call  print_pool
    jmp   .L_start_read

.L_start_status:
    test  r13d, r13d
    jnz   .L_start_unknown
    mov   edi, [rip + pool + pool.live]
    call  write_num
    say   m_live
    mov   edi, [rip + pool + pool.cap]
    call  write_num
    say   m_slotsmaps
    mov   edi, [rip + pool + pool.maps]
    call  write_num
    say   m_nl
    jmp   .L_start_read

.L_start_exit:
    xor   edi, edi
    mov   eax, 60
    syscall
