# challenge-topk.asm - Chapter 18, independent challenge: the K LARGEST numbers of a stream, in O(K) memory.
# A min-heap of at most K numbers holds the K largest seen so far. Its root is the SMALLEST of them, the one to beat:
# a new number that is larger than the root replaces it (pq_sift_down repairs the heap); anything else is ignored.
# However long the stream, memory stays at K elements, and each number costs at most log2(K) steps.
# Commands, one per line:
#   k N    keep the N largest (1 to 1000000) and forget everything seen; the program starts with k = 3
#   a V    offer the number V (0 to 4294967295)
#   t      print the numbers kept, largest first, and how many numbers were seen:  top 3 of 7 seen: 99 40 17
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib challenge-topk.asm -o c.o && ld -o c c.o
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "pq.inc"

.data
defstr m_top, "top "
defstr m_of, " of "
defstr m_seen, " seen:"
defstr m_bad, "bad arguments\n"
defstr m_unknown, "unknown command\n"
defstr m_oom, "out of memory\n"
defstr m_space, " "
defstr m_nl, "\n"

.bss
        .balign 8
q:      .skip vec_size
limit:  .skip 4
seen:   .skip 4
line:   .skip 64

.text
# offer(edi = value) -> eax = 1, or 0 if memory ran out
offer:
    push  rbx
    sub   rsp, 16
    mov   ebx, edi
    mov   eax, [rip + seen]
    inc   eax
    mov   [rip + seen], eax         # the sequence number of this value: it breaks ties (payload)
    mov   edx, eax
    mov   eax, [rip + q + vec.len]
    cmp   eax, [rip + limit]
    jae   .Loffer_full
    lea   rdi, [rip + q]            # room left: just push
    mov   esi, ebx
    call  pq_push
    jmp   .Loffer_out
.Loffer_full:
    mov   rax, [rip + q + vec.data]
    cmp   ebx, [rax + pq.prio]
    jbe   .Loffer_keep              # not larger than the smallest kept: ignore it
    mov   [rax + pq.prio], ebx      # replace the root IN PLACE ...
    mov   [rax + pq.payload], edx
    mov   rdi, rax
    mov   esi, [rip + q + vec.len]
    xor   edx, edx
    call  pq_sift_down              # ... and let it sink to where it belongs
.Loffer_keep:
    mov   eax, 1
.Loffer_out:
    add   rsp, 16
    pop   rbx
    ret

# report(): print the kept numbers, largest first (heapsort a COPY, so the heap goes on working)
report:
    push  rbx
    push  r12
    push  r13
    mov   r12d, [rip + q + vec.len]
    say   m_top
    mov   edi, r12d
    call  write_num
    say   m_of
    mov   edi, [rip + seen]
    call  write_num
    say   m_seen
    test  r12d, r12d
    jz    .Lreport_end
    lea   rdi, [r12*8]
    call  mem_alloc
    test  rax, rax
    jz    .Lreport_oom
    mov   rbx, rax
    mov   rdi, rax
    mov   rsi, [rip + q + vec.data]
    lea   rcx, [r12*8]
    cld
    rep movsb
    mov   rdi, rbx
    mov   esi, r12d
    call  pq_heapsort_desc
    xor   r13d, r13d
.Lreport_next:
    cmp   r13d, r12d
    jae   .Lreport_free
    say   m_space
    mov   edi, [rbx + r13*8 + pq.prio]
    call  write_num
    inc   r13d
    jmp   .Lreport_next
.Lreport_free:
    mov   rdi, rbx
    call  mem_free
.Lreport_end:
    say   m_nl
    jmp   .Lreport_out
.Lreport_oom:
    say   m_nl
    say   m_oom
.Lreport_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    lea   rdi, [rip + q]
    call  pq_init
    mov   dword ptr [rip + limit], 3
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_unknown
    mov   r12, rax
    movzx ebx, byte ptr [rip + line]
    cmp   bl, 't'
    jne   .L_start_arg
    cmp   r12, 1
    jne   .L_start_unknown
    call  report
    jmp   .L_start_read
.L_start_arg:
    cmp   bl, 'k'
    je    .L_start_have_cmd
    cmp   bl, 'a'
    jne   .L_start_unknown
.L_start_have_cmd:
    cmp   r12, 3
    jb    .L_start_bad
    cmp   byte ptr [rip + line + 1], ' '
    jne   .L_start_bad
    lea   rdi, [rip + line + 2]
    lea   rsi, [r12 - 2]
    call  parse_uint
    test  edx, edx
    jnz   .L_start_bad
    cmp   bl, 'a'
    je    .L_start_add
    test  eax, eax                  # k: 1 to 1000000
    jz    .L_start_bad
    cmp   eax, 1000000
    ja    .L_start_bad
    mov   [rip + limit], eax
    mov   dword ptr [rip + seen], 0
    lea   rdi, [rip + q]
    call  pq_free                   # forget everything seen
    jmp   .L_start_read
.L_start_add:
    mov   edi, eax
    call  offer
    test  eax, eax
    jnz   .L_start_read
    say   m_oom
    jmp   .L_start_read
.L_start_bad:
    say   m_bad
    jmp   .L_start_read
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
