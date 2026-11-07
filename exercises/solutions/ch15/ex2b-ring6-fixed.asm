; Exercise 2 (b): ring.asm with SLOTS = 6; wrap-around by 'if index >= SLOTS then subtract SLOTS'.
; ring.asm - a QUEUE (first in, first out) in a fixed-size RING BUFFER.
; Eight slots. `head` is the index of the oldest item; `count` is how many are stored. New items go at
; (head + count) mod 8; the oldest comes out at head. Because 8 is a power of two, "mod 8" is just AND 7:
; the indexes wrap around from the last slot to the first, which is why the buffer is a RING and no item
; ever has to move. Commands, one per line:   e N  (enqueue N)    d  (dequeue)    p  (print, oldest first)
; Build: make    Run: printf 'e 5\ne 6\nd\np\n' | ./ring
default rel
global _start
%include "io.inc"

SLOTS equ 6                         ; any size works now: wrapping is done with a comparison

section .data
defstr m_enq,     "enqueued "
defstr m_deq,     "dequeued "
defstr m_full,    "full", 10
defstr m_empty,   "empty", 10
defstr m_queue,   "queue:"
defstr m_none,    " (empty)"
defstr m_bad,     "unknown command", 10
defstr m_space,   " "
defstr m_nl,      10

section .bss
slots:  resd SLOTS
head:   resd 1
count:  resd 1
line:   resb 64

section .text
; enqueue(edi = value) -> eax = 1, or 0 if the queue is full
enqueue:
    mov   eax, [count]
    cmp   eax, SLOTS
    jae   .full
    add   eax, [head]
    cmp   eax, SLOTS
    jb    .in_range
    sub   eax, SLOTS               ; (head + count) mod SLOTS: head < SLOTS and count < SLOTS, so one subtraction is enough
.in_range:
    mov   [slots + rax*4], edi
    inc   dword [count]
    mov   eax, 1
    ret
.full:
    xor   eax, eax
    ret

; dequeue() -> eax = 1 and edx = the oldest value, or eax = 0 if the queue is empty
dequeue:
    cmp   dword [count], 0
    je    .empty
    mov   eax, [head]
    mov   edx, [slots + rax*4]
    inc   eax
    cmp   eax, SLOTS
    jb    .head_ok
    xor   eax, eax                  ; the head moves on, wrapping around
.head_ok:
    mov   [head], eax
    dec   dword [count]
    mov   eax, 1
    ret
.empty:
    xor   eax, eax
    ret

print_queue:
    push  rbx
    say   m_queue
    cmp   dword [count], 0
    jne   .some
    say   m_none
    jmp   .end
.some:
    xor   ebx, ebx
.item:
    say   m_space
    mov   eax, ebx
    add   eax, [head]
    cmp   eax, SLOTS
    jb    .p_ok
    sub   eax, SLOTS
.p_ok:
    mov   edi, [slots + rax*4]
    call  write_num
    inc   ebx
    cmp   ebx, [count]
    jb    .item
.end:
    say   m_nl
    pop   rbx
    ret

_start:
.read:
    mov   rdi, line
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .exit
    test  rax, rax
    jz    .unknown
    movzx ebx, byte [line]
    cmp   bl, 'd'
    je    .do_deq
    cmp   bl, 'p'
    je    .do_print
    cmp   bl, 'e'
    jne   .unknown
    ; "e N": the number starts at line[2]
    cmp   rax, 3
    jb    .unknown
    lea   rdi, [line + 2]
    lea   rsi, [rax - 2]
    call  parse_uint
    test  edx, edx
    jnz   .unknown
    mov   r12d, eax
    mov   edi, r12d
    call  enqueue
    test  eax, eax
    jz    .is_full
    say   m_enq
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .read
.is_full:
    say   m_full
    jmp   .read
.do_deq:
    call  dequeue
    test  eax, eax
    jz    .is_empty
    mov   r12d, edx
    say   m_deq
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .read
.is_empty:
    say   m_empty
    jmp   .read
.do_print:
    call  print_queue
    jmp   .read
.unknown:
    say   m_bad
    jmp   .read
.exit:
    mov   eax, 60
    xor   edi, edi
    syscall
