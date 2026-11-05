; brk_demo.asm - the oldest way to get memory: move the "program break", the end of the program's data area.
; brk(0) asks where the break is; brk(address) asks to move it there. The kernel returns the break it now has.
; Build: make    Run: ./brk_demo      Watch the calls: strace ./brk_demo
default rel
global _start
%include "io.inc"

section .data
defstr s_moved, "the break moved up by "
defstr s_bytes,   " bytes", 10
defstr s_wrote, "wrote 42 at the first and last new byte; read back "
defstr s_and,     " and "
defstr s_nl,      10
defstr s_back,    "after giving it back, the break is the original again: "
defstr s_yes,     "yes", 10
defstr s_no,      "NO", 10
defstr s_huge,    "asking for an absurd amount: the kernel keeps the old break (request refused): "

section .text
; brk(rdi = wanted address, or 0 to ask) -> rax = the break after the call
do_brk:
    mov   eax, 12                   ; brk
    syscall
    ret

_start:
    xor   edi, edi
    call  do_brk
    mov   r12, rax                  ; r12 = the original break
    lea   rdi, [r12 + 8192]         ; ask for two more pages
    call  do_brk
    mov   r13, rax                  ; r13 = the break now
    mov   rax, r13
    sub   rax, r12
    mov   r14, rax                  ; how far it moved
    mov   rdi, s_moved
    mov   esi, s_moved_len
    call  write_buf
    mov   edi, r14d
    call  write_num
    say   s_bytes
    ; the new memory is ours to use: [r12 .. r13)
    mov   byte [r12], 42
    mov   byte [r13 - 1], 42
    mov   rdi, s_wrote
    mov   esi, s_wrote_len
    call  write_buf
    movzx edi, byte [r12]
    call  write_num
    say   s_and
    movzx edi, byte [r13 - 1]
    call  write_num
    say   s_nl
    ; give it back
    mov   rdi, r12
    call  do_brk
    xor   ebx, ebx
    cmp   rax, r12
    sete  bl
    say   s_back
    test  ebx, ebx
    jz    .no
    say   s_yes
    jmp   .huge
.no:
    say   s_no
.huge:
    mov   rdi, 1 << 46              ; far beyond what the system can give
    call  do_brk
    mov   r15, rax
    mov   rdi, s_huge
    mov   esi, s_huge_len
    call  write_buf
    cmp   r15, r12
    jne   .bad
    say   s_yes
    jmp   .exit
.bad:
    say   s_no
.exit:
    mov   eax, 60
    xor   edi, edi
    syscall
