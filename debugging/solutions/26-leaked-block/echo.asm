# echo.asm: copy each input line into a block from the allocator, print it, and give the block back. Empty lines are skipped.
# Expected: for the input  "hi", "", "yo"  it prints  got: hi,  (empty line skipped),  got: yo  and exits with status 0.
.intel_syntax noprefix
.globl _start
.include "io.inc"
.include "heap.inc"

defstr got, "got: "
defstr skipped, "(empty line skipped)\n"
defstr nl, "\n"
.bss
line: .skip 128

.text
_start:
.L_start_next:
    mov   rdi, offset line
    mov   esi, 128
    call  read_line
    cmp   rax, -1
    je    .L_start_done
    mov   rbx, rax                  # rbx = length of the line
    lea   rdi, [rax + 1]
    call  mem_alloc                 # a private copy of the line, with room for a zero byte
    test  rax, rax
    jz    .L_start_done
    mov   r12, rax                  # r12 = the copy
    test  rbx, rbx
    jz    .L_start_empty
    mov   rdi, r12
    mov   rsi, offset line
    mov   rcx, rbx
    cld
    rep movsb
    say   got
    mov   rdi, r12
    mov   rsi, rbx
    call  write_buf
    say   nl
    mov   rdi, r12
    call  mem_free
    jmp   .L_start_next
.L_start_empty:
    say   skipped
    mov   rdi, r12                  # FIX: give the block back on THIS path too
    call  mem_free
    jmp   .L_start_next             # on to the next line
.L_start_done:
    mov   eax, 60
    xor   edi, edi
    syscall
