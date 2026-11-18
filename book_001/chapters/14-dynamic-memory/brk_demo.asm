# brk_demo.asm - the oldest way to get memory: move the "program break", the end of the program's data area.
# brk(0) asks where the break is; brk(address) asks to move it there. The kernel returns the break it now has.
# Build: make    Run: ./brk_demo      Watch the calls: strace ./brk_demo
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr s_moved, "the break moved up by "
defstr s_bytes, " bytes\n"
defstr s_wrote, "wrote 42 at the first and last new byte; read back "
defstr s_and, " and "
defstr s_nl, "\n"
defstr s_back, "after giving it back, the break is the original again: "
defstr s_yes, "yes\n"
defstr s_no, "NO\n"
defstr s_huge, "asking for an absurd amount: the kernel keeps the old break (request refused): "

.text
# brk(rdi = wanted address, or 0 to ask) -> rax = the break after the call
do_brk:
    mov   eax, 12                   # brk
    syscall
    ret

_start:
    xor   edi, edi
    call  do_brk
    mov   r12, rax                  # r12 = the original break
    lea   rdi, [r12 + 8192]         # ask for two more pages
    call  do_brk
    mov   r13, rax                  # r13 = the break now
    mov   rax, r13
    sub   rax, r12
    mov   r14, rax                  # how far it moved
    mov   rdi, offset s_moved
    mov   esi, offset s_moved_len
    call  write_buf
    mov   edi, r14d
    call  write_num
    say   s_bytes
# the new memory is ours to use: [r12 .. r13)
    mov   byte ptr [r12], 42
    mov   byte ptr [r13 - 1], 42
    mov   rdi, offset s_wrote
    mov   esi, offset s_wrote_len
    call  write_buf
    movzx edi, byte ptr [r12]
    call  write_num
    say   s_and
    movzx edi, byte ptr [r13 - 1]
    call  write_num
    say   s_nl
# give it back
    mov   rdi, r12
    call  do_brk
    xor   ebx, ebx
    cmp   rax, r12
    sete  bl
    say   s_back
    test  ebx, ebx
    jz    .L_start_no
    say   s_yes
    jmp   .L_start_huge
.L_start_no:
    say   s_no
.L_start_huge:
    mov   rdi, 1 << 46              # far beyond what the system can give
    call  do_brk
    mov   r15, rax
    mov   rdi, offset s_huge
    mov   esi, offset s_huge_len
    call  write_buf
    cmp   r15, r12
    jne   .L_start_bad
    say   s_yes
    jmp   .L_start_exit
.L_start_bad:
    say   s_no
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
