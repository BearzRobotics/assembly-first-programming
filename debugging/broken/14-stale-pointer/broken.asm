; broken.asm - a scoreboard that grows as scores are added, and remembers where the best score is.
; Build: make    Run: ./broken
default rel
global _start
%include "io.inc"
%include "heap.inc"

section .data
defstr s_a,  "score board has room for 2 scores; best so far is the second one (value "
defstr s_b,  ")", 10
defstr s_c,  "added two more scores; the board has room for 4", 10
defstr s_d,  "raising the best score to 99...", 10
defstr s_e,  "the best score is now "
defstr s_nl, 10

section .text
_start:
    mov   edi, 8                    ; room for two 4-byte scores
    call  mem_alloc
    mov   rbx, rax                  ; rbx = the scoreboard
    mov   dword [rbx], 10
    mov   dword [rbx + 4], 20
    lea   r12, [rbx + 4]            ; r12 = "the best score": a pointer INTO the scoreboard
    say   s_a
    mov   edi, [r12]
    call  write_num
    say   s_b
    mov   rdi, rbx                  ; the board is full: make it bigger
    mov   esi, 16
    call  mem_resize
    test  rax, rax
    jz    .done
    mov   rbx, rax                  ; the board has moved: rbx is up to date
    mov   dword [rbx + 8], 5
    mov   dword [rbx + 12], 7
    say   s_c
    say   s_d
    mov   dword [r12], 99           ; raise the best score
    say   s_e
    mov   edi, [r12]
    call  write_num
    say   s_nl
.done:
    mov   eax, 60
    xor   edi, edi
    syscall
