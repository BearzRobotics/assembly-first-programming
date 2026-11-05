; fixed.asm - lo = mid + 1: the range always shrinks, so the loop always ends.
; Build: make    Run: ./broken
default rel
global _start
%include "io.inc"

section .data
numbers: dd 0, 2, 4, 6, 8, 10, 12, 14, 16, 18
N equ 10
defstr looking, "searching for "
defstr colon,   ": "
defstr found_at, "found at index "
defstr not_found, "not found", 10
defstr nl, 10

section .text
; binary_search(rdi = array, esi = count, edx = target) -> rax = index, or -1
binary_search:
    mov   r8d, edx                  ; the target
    xor   ecx, ecx                  ; lo = 0
    mov   r9d, esi                  ; hi = count
.again:
    cmp   ecx, r9d
    jae   .missing
    mov   eax, r9d
    sub   eax, ecx
    shr   eax, 1
    add   eax, ecx                  ; mid
    mov   r11d, [rdi + rax*4]
    cmp   r11d, r8d
    je    .found
    jb    .go_right
    mov   r9d, eax                  ; hi = mid
    jmp   .again
.go_right:
    lea   ecx, [rax + 1]            ; lo = mid + 1  (array[mid] was already compared and rejected)
    jmp   .again
.found:
    ret
.missing:
    mov   rax, -1
    ret

; try(edi = target)
try:
    push  r12
    push  r13
    mov   r12d, edi
    say   looking
    mov   edi, r12d
    call  write_num
    say   colon
    mov   rdi, numbers
    mov   esi, N
    mov   edx, r12d
    call  binary_search
    cmp   rax, -1
    je    .no
    mov   r13d, eax
    say   found_at
    mov   edi, r13d
    call  write_num
    say   nl
    jmp   .out
.no:
    say   not_found
.out:
    pop   r13
    pop   r12
    ret

_start:
    mov   edi, 6
    call  try
    mov   edi, 7
    call  try
    mov   eax, 60
    xor   edi, edi
    syscall
