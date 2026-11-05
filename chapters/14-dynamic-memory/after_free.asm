; after_free.asm - what happens when you use a block after giving it back. With this allocator the answer is: a crash.
; Build: make    Run: ./after_free; echo $?       In GDB: break after_free.asm:27, break after_free.asm:31, run, info proc mappings, continue, info proc mappings
default rel
global _start
%include "io.inc"
%include "heap.inc"

section .data
defstr s_alloc, "allocated; writing 42 into it", 10
defstr s_read,  "reading it back: "
defstr s_free,  "freed the block", 10
defstr s_after, "reading it again after the free...", 10
defstr s_never, "(never printed)", 10
defstr s_nl,    10

section .text
_start:
    mov   edi, 100
    call  mem_alloc
    mov   rbx, rax
    say   s_alloc
    mov   byte [rbx], 42
    say   s_read
    movzx edi, byte [rbx]
    call  write_num
    say   s_nl
    mov   rdi, rbx
    call  mem_free
    say   s_free
    say   s_after
    movzx edi, byte [rbx]           ; USE AFTER FREE: the page is no longer mapped
    call  write_num
    say   s_never
    mov   eax, 60
    xor   edi, edi
    syscall
