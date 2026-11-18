# challenge-sizeclass.asm - Chapter 19, independent challenge: a size-class allocator made of TWO pools.
# Objects of 1 to 16 bytes go to a pool of 16-byte slots (class 0), objects of 17 to 64 bytes to a pool of 64-byte slots (class 1).
# The caller gets ONE kind of handle: the class is hidden in the top bit of the handle's index field, so sc_get and sc_free
# know which pool to ask without being told. (Real allocators work this way: jemalloc, tcmalloc, and Zig's GeneralPurposeAllocator
# keep one free list per size class.) Commands, one per line:
#   a SIZE V   allocate SIZE bytes (1..64), store V in the first four bytes; prints the handle as INDEX:GENERATION
#   g I G      get: prints the number in the slot, or "stale"
#   f I G      free: prints "freed" or "stale"
#   s          status: how many slots of each class are in use, out of how many
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "pool.inc"

.equ CLASS_BIT, 0x80000000

.data
defstr m_handle, "handle "
defstr m_value, "value "
defstr m_stale, "stale\n"
defstr m_freed, "freed\n"
defstr m_noclass, "no size class for that size\n"
defstr m_small, "small "
defstr m_large, ", large "
defstr m_of, " of "
defstr m_colon, ":"
defstr m_unknown, "unknown command\n"
defstr m_fatal, "could not make the pools\n"
defstr m_oom, "out of memory\n"
defstr m_nl, "\n"

.bss
pools:  .skip 2 * pool_size         # pool 0: 16-byte slots; pool 1: 64-byte slots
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

# sc_alloc(esi = size) -> rax = handle (class in the top bit of the index), rdx = the slot's address; rax = 0 if no class fits or memory ran out
sc_alloc:
    sub   rsp, 8
    test  esi, esi
    jz    .Lsc_alloc_none
    cmp   esi, 16
    jbe   .Lsc_alloc_small
    cmp   esi, 64
    ja    .Lsc_alloc_none
    lea   rdi, [rip + pools + pool_size]
    call  pool_alloc
    test  rax, rax
    jz    .Lsc_alloc_out
    mov   ecx, CLASS_BIT
    or    rax, rcx                    # class 1: set the top bit of the index
    jmp   .Lsc_alloc_out
.Lsc_alloc_small:
    lea   rdi, [rip + pools]
    call  pool_alloc
    jmp   .Lsc_alloc_out
.Lsc_alloc_none:
    xor   eax, eax
.Lsc_alloc_out:
    add   rsp, 8
    ret

# sc_pick(rsi = handle) -> rdi = the pool that handle belongs to, rsi = the handle with the class bit cleared
sc_pick:
    lea   rdi, [rip + pools]
    test  esi, esi
    jns   .Lsc_pick_done              # top bit clear: class 0
    lea   rdi, [rip + pools + pool_size]
    mov   eax, CLASS_BIT
    not   eax                         # a 32-bit not: clears the bit in the index part only
    mov   ecx, esi
    and   ecx, eax                    # the index without the class bit
    shr   rsi, 32
    shl   rsi, 32                     # keep the generation, drop the old index
    or    rsi, rcx
.Lsc_pick_done:
    ret

# sc_get(rsi = handle) -> rax = the slot's address, or 0 if the handle is stale
sc_get:
    sub   rsp, 8
    call  sc_pick
    call  pool_get
    add   rsp, 8
    ret

# sc_free(rsi = handle) -> eax = 1 if freed, 0 if stale
sc_free:
    sub   rsp, 8
    call  sc_pick
    call  pool_free
    add   rsp, 8
    ret

# make_handle(edi = index, esi = generation) -> rax = the 64-bit handle
make_handle:
    mov   eax, esi
    shl   rax, 32
    mov   edi, edi
    or    rax, rdi
    ret

_start:
    lea   rdi, [rip + pools]
    mov   esi, 16
    mov   edx, 4
    call  pool_init
    test  rax, rax
    jnz   .L_start_fatal
    lea   rdi, [rip + pools + pool_size]
    mov   esi, 64
    mov   edx, 4
    call  pool_init
    test  rax, rax
    jz    .L_start_read
.L_start_fatal:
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
    cmp   bl, 'a'
    je    .L_start_alloc
    cmp   bl, 'g'
    je    .L_start_get
    cmp   bl, 'f'
    je    .L_start_freeit
    cmp   bl, 's'
    je    .L_start_status
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read

.L_start_alloc:
    cmp   r13d, 2
    jne   .L_start_unknown
    mov   esi, [rip + args]
    call  sc_alloc
    test  rax, rax
    jnz   .L_start_alloc_ok
    say   m_noclass
    jmp   .L_start_read
.L_start_alloc_ok:
    mov   r12, rax
    mov   ecx, [rip + args + 4]
    mov   [rdx], ecx
    say   m_handle
    mov   edi, r12d
    call  write_num
    say   m_colon
    mov   rdi, r12
    shr   rdi, 32
    call  write_num
    say   m_nl
    jmp   .L_start_read

.L_start_get:
    cmp   r13d, 2
    jne   .L_start_unknown
    mov   edi, [rip + args]
    mov   esi, [rip + args + 4]
    call  make_handle
    mov   rsi, rax
    call  sc_get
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
    mov   rsi, rax
    call  sc_free
    test  eax, eax
    jz    .L_start_isstale
    say   m_freed
    jmp   .L_start_read

.L_start_status:
    test  r13d, r13d
    jnz   .L_start_unknown
    say   m_small
    mov   edi, [rip + pools + pool.live]
    call  write_num
    say   m_of
    mov   edi, [rip + pools + pool.cap]
    call  write_num
    say   m_large
    mov   edi, [rip + pools + pool_size + pool.live]
    call  write_num
    say   m_of
    mov   edi, [rip + pools + pool_size + pool.cap]
    call  write_num
    say   m_nl
    jmp   .L_start_read

.L_start_exit:
    xor   edi, edi
    mov   eax, 60
    syscall
