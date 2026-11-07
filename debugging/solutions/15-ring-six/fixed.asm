# fixed.asm - broken.asm with the wrap-around done by comparison instead of AND (works for any number of slots).
# ring.asm - a QUEUE (first in, first out) in a fixed-size RING BUFFER.
# Eight slots. `head` is the index of the oldest item; `count` is how many are stored. New items go at
# (head + count) mod 8; the oldest comes out at head. Because 8 is a power of two, "mod 8" is just AND 7:
# the indexes wrap around from the last slot to the first, which is why the buffer is a RING and no item
# ever has to move. Commands, one per line:   e N  (enqueue N)    d  (dequeue)    p  (print, oldest first)
# Build: make    Run: printf 'e 5\ne 6\nd\np\n' | ./ring
.intel_syntax noprefix

.globl _start
.include "io.inc"

.equ SLOTS, 6                       # any size works now: wrapping is done with a comparison

.data
defstr m_enq, "enqueued "
defstr m_deq, "dequeued "
defstr m_full, "full\n"
defstr m_empty, "empty\n"
defstr m_queue, "queue:"
defstr m_none, " (empty)"
defstr m_bad, "unknown command\n"
defstr m_space, " "
defstr m_nl, "\n"

.bss
slots:  .skip 4 * SLOTS
head:   .skip 4
count:  .skip 4
line:   .skip 64

.text
# enqueue(edi = value) -> eax = 1, or 0 if the queue is full
enqueue:
    mov   eax, [rip + count]
    cmp   eax, offset SLOTS
    jae   .Lenqueue_full
    add   eax, [rip + head]
    cmp   eax, offset SLOTS
    jb    .Lenqueue_in_range
    sub   eax, offset SLOTS        # (head + count) mod SLOTS: head < SLOTS and count < SLOTS, so one subtraction is enough
.Lenqueue_in_range:
    mov   [slots + rax*4], edi
    inc   dword ptr [rip + count]
    mov   eax, 1
    ret
.Lenqueue_full:
    xor   eax, eax
    ret

# dequeue() -> eax = 1 and edx = the oldest value, or eax = 0 if the queue is empty
dequeue:
    cmp   dword ptr [rip + count], 0
    je    .Ldequeue_empty
    mov   eax, [rip + head]
    mov   edx, [slots + rax*4]
    inc   eax
    cmp   eax, offset SLOTS
    jb    .Ldequeue_head_ok
    xor   eax, eax                  # the head moves on, wrapping around
.Ldequeue_head_ok:
    mov   [rip + head], eax
    dec   dword ptr [rip + count]
    mov   eax, 1
    ret
.Ldequeue_empty:
    xor   eax, eax
    ret

print_queue:
    push  rbx
    say   m_queue
    cmp   dword ptr [rip + count], 0
    jne   .Lprint_queue_some
    say   m_none
    jmp   .Lprint_queue_end
.Lprint_queue_some:
    xor   ebx, ebx
.Lprint_queue_item:
    say   m_space
    mov   eax, ebx
    add   eax, [rip + head]
    cmp   eax, offset SLOTS
    jb    .Lprint_queue_p_ok
    sub   eax, offset SLOTS
.Lprint_queue_p_ok:
    mov   edi, [slots + rax*4]
    call  write_num
    inc   ebx
    cmp   ebx, [rip + count]
    jb    .Lprint_queue_item
.Lprint_queue_end:
    say   m_nl
    pop   rbx
    ret

_start:
.L_start_read:
    mov   rdi, offset line
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_unknown
    movzx ebx, byte ptr [rip + line]
    cmp   bl, 'd'
    je    .L_start_do_deq
    cmp   bl, 'p'
    je    .L_start_do_print
    cmp   bl, 'e'
    jne   .L_start_unknown
# "e N": the number starts at line[2]
    cmp   rax, 3
    jb    .L_start_unknown
    lea   rdi, [rip + line + 2]
    lea   rsi, [rax - 2]
    call  parse_uint
    test  edx, edx
    jnz   .L_start_unknown
    mov   r12d, eax
    mov   edi, r12d
    call  enqueue
    test  eax, eax
    jz    .L_start_is_full
    say   m_enq
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_is_full:
    say   m_full
    jmp   .L_start_read
.L_start_do_deq:
    call  dequeue
    test  eax, eax
    jz    .L_start_is_empty
    mov   r12d, edx
    say   m_deq
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_is_empty:
    say   m_empty
    jmp   .L_start_read
.L_start_do_print:
    call  print_queue
    jmp   .L_start_read
.L_start_unknown:
    say   m_bad
    jmp   .L_start_read
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
