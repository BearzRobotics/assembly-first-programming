# after_free.asm - what happens when you use a block after giving it back. With this allocator the answer is: a crash.
# Build: make    Run: ./after_free; echo $?       In GDB: break after_free.asm:27, break after_free.asm:31, run, info proc mappings, continue, info proc mappings
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "heap.inc"

.data
defstr s_alloc, "allocated; writing 42 into it\n"
defstr s_read, "reading it back: "
defstr s_free, "freed the block\n"
defstr s_after, "reading it again after the free...\n"
defstr s_never, "(never printed)\n"
defstr s_nl, "\n"

.text
_start:
    mov   edi, 100
    call  mem_alloc
    mov   rbx, rax
    say   s_alloc
    mov   byte ptr [rbx], 42
    say   s_read
    movzx edi, byte ptr [rbx]
    call  write_num
    say   s_nl
block_in_use:                       # (labels to put debugger breakpoints on)
    mov   rdi, rbx
    call  mem_free
    say   s_free
    say   s_after
block_freed:
    movzx edi, byte ptr [rbx]       # USE AFTER FREE: the page is no longer mapped
    call  write_num
    say   s_never
    mov   eax, 60
    xor   edi, edi
    syscall
