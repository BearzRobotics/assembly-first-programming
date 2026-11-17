# arena.asm - a command-line driver for the ARENA allocator (lib/arena.inc). One arena of 4096 bytes; commands, one per line:
#   a SIZE ALIGN   allocate SIZE bytes aligned to ALIGN (a power of two, 1..4096); prints the OFFSET from the start of the arena
#   m              remember the cursor (a MARK); up to 8 marks, kept in a stack
#   r              release: move the cursor back to the most recent mark (and forget the mark)
#   x              reset: move the cursor back to 0
#   t N            trim: move the cursor back to offset N (only down, only inside the used part)
#   s              status: bytes used, capacity, the high-water mark, how many marks are remembered
# Build: make    Run: printf 'a 3 1\na 4 4\ns\n' | ./arena
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "arena.inc"

.equ CAP, 4096
.equ MAXMARKS, 8

.data
defstr m_off, "offset "
defstr m_oom, "out of memory\n"
defstr m_badalign, "bad alignment\n"
defstr m_mark, "mark "
defstr m_at, " at "
defstr m_toomany, "too many marks\n"
defstr m_nomark, "no mark\n"
defstr m_released, "released to "
defstr m_stale, "stale mark\n"
defstr m_reset, "reset (was "
defstr m_close, ")\n"
defstr m_trimmed, "trimmed to "
defstr m_badtrim, "bad trim\n"
defstr m_used, "used "
defstr m_of, " of "
defstr m_peak, ", peak "
defstr m_marks, ", marks "
defstr m_unknown, "unknown command\n"
defstr m_fatal, "could not make the arena\n"
defstr m_nl, "\n"

.bss
arena:  .skip arena_size
marks:  .skip 8 * MAXMARKS
nmarks: .skip 4
line:   .skip 64
args:   .skip 16

.text
# parse_args(rsi = length of the line) -> eax = how many numbers follow the command letter (they are stored in args),
# or -1 if the line is not "C" or "C N" or "C N N" ... (single spaces, digits only, at most three numbers)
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
    mov   r12, 2                    # where the current number starts
.Lparse_args_token:
    mov   r15, r12
.Lparse_args_scan:                  # find the end of the number: a space, or the end of the line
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

_start:
    lea   rdi, [rip + arena]
    mov   esi, CAP
    call  arena_init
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
    jnz   .L_start_unknown          # longer than the buffer
    test  rax, rax
    jz    .L_start_unknown
    mov   r12, rax
    movzx ebx, byte ptr [rip + line]
    mov   rsi, r12
    call  parse_args
    cmp   eax, -1
    je    .L_start_unknown
    mov   r13d, eax                 # the number of arguments
    cmp   bl, 'a'
    je    .L_start_alloc
    cmp   bl, 'm'
    je    .L_start_mark
    cmp   bl, 'r'
    je    .L_start_release
    cmp   bl, 'x'
    je    .L_start_reset
    cmp   bl, 't'
    je    .L_start_trim
    cmp   bl, 's'
    je    .L_start_status
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read

.L_start_alloc:
    cmp   r13d, 2
    jne   .L_start_unknown
    mov   esi, [rip + args]         # size
    mov   edx, [rip + args + 4]     # alignment: a power of two from 1 to 4096
    lea   eax, [rdx - 1]
    test  eax, edx                  # a power of two has no bit in common with itself minus one
    jnz   .L_start_badalign
    test  edx, edx
    jz    .L_start_badalign
    cmp   edx, 4096
    ja    .L_start_badalign
    lea   rdi, [rip + arena]
    call  arena_alloc
    test  rax, rax
    jz    .L_start_oom
    sub   rax, [rip + arena + arena.base]
    mov   r12, rax
    say   m_off
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_badalign:
    say   m_badalign
    jmp   .L_start_read
.L_start_oom:
    say   m_oom
    jmp   .L_start_read

.L_start_mark:
    test  r13d, r13d
    jnz   .L_start_unknown
    mov   eax, [rip + nmarks]
    cmp   eax, MAXMARKS
    jae   .L_start_toomany
    lea   rdi, [rip + arena]
    call  arena_mark
    mov   ecx, [rip + nmarks]
    lea   rdx, [rip + marks]
    mov   [rdx + rcx*8], rax
    mov   r12, rax
    inc   ecx
    mov   [rip + nmarks], ecx
    say   m_mark
    mov   edi, [rip + nmarks]
    call  write_num
    say   m_at
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_toomany:
    say   m_toomany
    jmp   .L_start_read

.L_start_release:
    test  r13d, r13d
    jnz   .L_start_unknown
    mov   ecx, [rip + nmarks]
    test  ecx, ecx
    jz    .L_start_nomark
    dec   ecx
    mov   [rip + nmarks], ecx
    lea   rdx, [rip + marks]
    mov   rsi, [rdx + rcx*8]
    mov   r12, rsi
    lea   rdi, [rip + arena]
    call  arena_release
    test  rax, rax
    jnz   .L_start_stale
    say   m_released
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_stale:
    say   m_stale
    jmp   .L_start_read
.L_start_nomark:
    say   m_nomark
    jmp   .L_start_read

.L_start_reset:
    test  r13d, r13d
    jnz   .L_start_unknown
    lea   rdi, [rip + arena]
    call  arena_reset
    mov   r12, rax
    say   m_reset
    mov   edi, r12d
    call  write_num
    say   m_close
    jmp   .L_start_read

.L_start_trim:
    cmp   r13d, 1
    jne   .L_start_unknown
    mov   esi, [rip + args]
    mov   r12d, esi
    add   rsi, [rip + arena + arena.base]
    lea   rdi, [rip + arena]
    call  arena_trim
    test  rax, rax
    jnz   .L_start_badtrim
    say   m_trimmed
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_badtrim:
    say   m_badtrim
    jmp   .L_start_read

.L_start_status:
    test  r13d, r13d
    jnz   .L_start_unknown
    say   m_used
    mov   edi, [rip + arena + arena.used]
    call  write_num
    say   m_of
    mov   edi, [rip + arena + arena.cap]
    call  write_num
    say   m_peak
    mov   edi, [rip + arena + arena.peak]
    call  write_num
    say   m_marks
    mov   edi, [rip + nmarks]
    call  write_num
    say   m_nl
    jmp   .L_start_read

.L_start_exit:
    xor   edi, edi
    mov   eax, 60
    syscall
