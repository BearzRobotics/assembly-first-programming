# fixed.asm - Chapter 19, the solution to the broken program: a graveyard of four slots with handles.
# The program buries two characters, clears the graveyard, buries a third, and then tries to undo the FIRST burial with the handle
# it kept. A handle that names a slot that has since been freed must be REJECTED. This program, fixed, says so.
# Expected output of a correct program:   undo 0:1 -> stale     (the entry it named was cleared)
#                                         undo 1:1 -> stale
# Try:  make && ./fixed
.intel_syntax noprefix

.globl _start
.include "io.inc"

.equ SLOTS, 4
.equ SLOT_SIZE, 16                  # a length-prefixed name of at most 15 bytes

.data
defstr m_buried, "buried "
defstr m_as, " as "
defstr m_cleared, "graveyard cleared\n"
defstr m_undo, "undo "
defstr m_arrow, " -> "
defstr m_stale, "stale\n"
defstr m_colon, ":"
defstr m_nl, "\n"
defstr n_brannoc, "Brannoc"
defstr n_isolde, "Isolde"
defstr n_pip, "Pip"

.bss
slots:  .skip SLOTS * SLOT_SIZE     # the objects
gens:   .skip SLOTS * 4             # the generation of each slot: it goes up when the slot is freed
used:   .skip SLOTS                 # 1 if the slot holds an object

.text
# gy_alloc(rdi = name, rsi = length) -> rax = handle (generation << 32 | index), or 0 if every slot is in use
# Takes the first unused slot, copies the name in, and stamps the handle with the slot's CURRENT generation.
gy_alloc:
    xor   ecx, ecx
.Lgy_alloc_scan:
    cmp   ecx, SLOTS
    jae   .Lgy_alloc_full
    cmp   byte ptr [used + rcx], 0
    je    .Lgy_alloc_take
    inc   ecx
    jmp   .Lgy_alloc_scan
.Lgy_alloc_take:
    mov   byte ptr [used + rcx], 1
    mov   r8d, ecx
    shl   r8d, 4                    # slot index * 16
    mov   [slots + r8], sil         # length byte
    xor   edx, edx
.Lgy_alloc_copy:
    cmp   rdx, rsi
    jae   .Lgy_alloc_copied
    movzx eax, byte ptr [rdi + rdx]
    mov   [slots + r8 + 1 + rdx], al
    inc   rdx
    jmp   .Lgy_alloc_copy
.Lgy_alloc_copied:
    mov   eax, [gens + rcx*4]
    inc   eax                       # generations start at 1, so that a handle is never 0
    shl   rax, 32
    or    rax, rcx
    ret
.Lgy_alloc_full:
    xor   eax, eax
    ret

# gy_get(rdi = handle) -> rax = address of the slot, or 0 if the handle is stale
gy_get:
    mov   eax, edi                  # the index
    cmp   eax, SLOTS
    jae   .Lgy_get_stale
    cmp   byte ptr [used + rax], 0
    je    .Lgy_get_stale            # nothing lives there now
    mov   rsi, rdi
    shr   rsi, 32                   # the generation in the handle
    mov   ecx, [gens + rax*4]
    inc   ecx                       # the slot's current generation (stored minus one: see gy_alloc)
    cmp   ecx, esi
    jne   .Lgy_get_stale            # the slot has been freed and reused since this handle was made
    shl   eax, 4
    lea   rax, [slots + rax]
    ret
.Lgy_get_stale:
    xor   eax, eax
    ret

# gy_free(rdi = handle) -> eax = 1 if freed, 0 if the handle was stale
gy_free:
    push  rdi
    call  gy_get
    pop   rdi
    test  rax, rax
    jz    .Lgy_free_stale
    mov   eax, edi
    mov   byte ptr [used + rax], 0
    inc   dword ptr [gens + rax*4]  # the slot's generation goes up: every handle made before now is stale
    mov   eax, 1
    ret
.Lgy_free_stale:
    xor   eax, eax
    ret

# gy_clear_all(): free every slot at once (what a "forget the graveyard" command does)
# THE FIX: freeing a slot means TWO things (mark it unused AND raise its generation), so a bulk free must do both for every slot
# it frees. Here every slot that is in use gets the generation bump that gy_free would have given it. (Better still: make gy_clear_all
# call the one function that frees a slot, so there is only one place where "free" is defined.)
gy_clear_all:
    xor   ecx, ecx
.Lgy_clear_all_next:
    cmp   byte ptr [used + rcx], 0
    je    .Lgy_clear_all_skip
    mov   byte ptr [used + rcx], 0
    inc   dword ptr [gens + rcx*4]  # the line the broken program forgot
.Lgy_clear_all_skip:
    inc   ecx
    cmp   ecx, SLOTS
    jb    .Lgy_clear_all_next
    ret

# bury(rdi = name, rsi = length): put a name in the graveyard and print the handle; rax = the handle
bury:
    push  rbx
    push  r12
    push  r13
    mov   r12, rdi
    mov   r13, rsi
    say   m_buried
    mov   rdi, r12
    mov   rsi, r13
    call  write_buf
    say   m_as
    mov   rdi, r12
    mov   rsi, r13
    call  gy_alloc
    mov   rbx, rax
    mov   edi, ebx
    call  write_num
    say   m_colon
    mov   rdi, rbx
    shr   rdi, 32
    call  write_num
    say   m_nl
    mov   rax, rbx
    pop   r13
    pop   r12
    pop   rbx
    ret

# undo(rdi = handle): look the handle up and print the name in the slot, or "stale"
undo:
    push  rbx
    mov   rbx, rdi
    say   m_undo
    mov   edi, ebx
    call  write_num
    say   m_colon
    mov   rdi, rbx
    shr   rdi, 32
    call  write_num
    say   m_arrow
    mov   rdi, rbx
    call  gy_get
    test  rax, rax
    jz    .Lundo_stale
    lea   rdi, [rax + 1]
    movzx esi, byte ptr [rax]
    call  write_buf
    say   m_nl
    pop   rbx
    ret
.Lundo_stale:
    say   m_stale
    pop   rbx
    ret

_start:
    mov   rdi, offset n_brannoc
    mov   esi, offset n_brannoc_len
    call  bury
    mov   r12, rax                  # the handle of the first burial: kept on an "undo stack"
    mov   rdi, offset n_isolde
    mov   esi, offset n_isolde_len
    call  bury
    mov   r13, rax                  # the handle of the second
    call  gy_clear_all
    say   m_cleared
    mov   rdi, offset n_pip
    mov   esi, offset n_pip_len
    call  bury
    mov   rdi, r12
    call  undo
    mov   rdi, r13
    call  undo
    xor   edi, edi
    mov   eax, 60
    syscall
