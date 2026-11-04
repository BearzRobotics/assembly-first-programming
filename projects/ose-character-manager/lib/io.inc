; io.inc - shared input/output helpers for the OSE character manager.
; Included with:  %include "io.inc"   (assemble with  nasm -I ../../projects/ose-character-manager/lib/ ...)
; This is textual inclusion: the assembler pastes the file in. Chapter 19 replaces it with real linking.
;
; Everything follows the System V AMD64 calling convention (Chapter 9):
;   arguments rdi, rsi, rdx, rcx, r8, r9; results rax (and rdx); callee-saved rbx rbp r12-r15.

; ---- text macros --------------------------------------------------------------------------
; defstr NAME, "text", 10   defines NAME (the bytes) and NAME_len (their count)
; CAUTION: NAME must not be a register or instruction name (sp, ax, si, int, str, ...). NASM then reports a
; confusing error such as "label, instruction or prefix expected at start of line, found `sp'".
%macro defstr 2+
%1:     db %2
%1_len: equ $ - %1
%endmacro

; say NAME   prints a string defined with defstr
%macro say 1
    mov   rdi, %1
    mov   esi, %1_len
    call  write_buf
%endmacro

section .text

; write_buf(rdi = address, rsi = length) -> rax = bytes written, or -errno
write_buf:
    mov   rdx, rsi
    mov   rsi, rdi
    mov   edi, 1
    mov   eax, 1
    syscall
    ret

; strlen(rdi = zero-terminated string) -> rax = length
strlen:
    xor   eax, eax
.scan:
    cmp   byte [rdi + rax], 0
    je    .done
    inc   rax
    jmp   .scan
.done:
    ret

; write_z(rdi = zero-terminated string)
write_z:
    push  rdi
    call  strlen
    pop   rdi
    mov   rsi, rax
    jmp   write_buf

; write_p(rdi = length-prefixed string)
write_p:
    movzx esi, byte [rdi]
    inc   rdi
    jmp   write_buf

; write_num(edi = unsigned number): print it in decimal
write_num:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 16
    lea   rsi, [rsp + 16]
    mov   eax, edi
    mov   ecx, 10
.digit:
    xor   edx, edx
    div   ecx
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .digit
    lea   rdx, [rsp + 16]
    sub   rdx, rsi
    mov   rdi, rsi
    mov   rsi, rdx
    call  write_buf
    leave
    ret

; write_num_pad(edi = unsigned number, esi = width): print the number right-aligned in `width` columns
; (padded with spaces on the left; a number wider than `width` is printed in full)
write_num_pad:
    push  rbx
    push  r12
    sub   rsp, 8                    ; [rsp] holds one space character; also keeps rsp aligned
    mov   ebx, edi                  ; the number
    mov   r12d, esi                 ; the width
    mov   eax, ebx
    mov   ecx, 1                    ; ecx = how many digits the number has
    mov   r8d, 10
.count:
    cmp   eax, 10
    jb    .counted
    xor   edx, edx
    div   r8d
    inc   ecx
    jmp   .count
.counted:
    sub   r12d, ecx                 ; r12 = spaces needed
    jbe   .print                    ; width <= digits: no padding (unsigned: also catches "negative")
    mov   byte [rsp], ' '
.pad:
    mov   rdi, rsp
    mov   esi, 1
    call  write_buf
    dec   r12d
    jnz   .pad
.print:
    mov   edi, ebx
    call  write_num
    add   rsp, 8
    pop   r12
    pop   rbx
    ret

; read_line(rdi = buffer, rsi = capacity) -> rax = bytes stored, or -1 at end of input
;                                            edx = 1 if the line was longer than the capacity
; Reads one line from standard input (up to and including the newline). The newline is NOT stored.
; At most `capacity` bytes are stored; the rest of a longer line is read and discarded, so the
; next call starts at the next line. The buffer is not zero-terminated: use the returned length.
; End of input after some characters (no final newline) still returns those characters;
; end of input with nothing read returns -1.
read_line:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8                    ; [rsp] = a one-byte local buffer; also keeps rsp 16-aligned
    mov   rbx, rdi                  ; rbx = caller's buffer
    mov   r12, rsi                  ; r12 = capacity
    xor   r13d, r13d                ; r13 = bytes stored so far
    xor   r14d, r14d                ; r14 = 1 if we had to drop bytes
    xor   r15d, r15d                ; r15 = 1 once we have read any byte at all
.next_byte:
    xor   eax, eax                  ; read(0, rsp, 1)
    xor   edi, edi
    mov   rsi, rsp
    mov   edx, 1
    syscall
    test  rax, rax
    jle   .end_of_input             ; 0 = end of input, negative = error
    mov   r15d, 1
    movzx eax, byte [rsp]
    cmp   al, 10
    je    .have_line                ; newline ends the line
    cmp   r13, r12
    jae   .drop                     ; buffer full
    mov   [rbx + r13], al
    inc   r13
    jmp   .next_byte
.drop:
    mov   r14d, 1
    jmp   .next_byte
.end_of_input:
    test  r15d, r15d
    jz    .nothing
.have_line:
    mov   rax, r13
    mov   edx, r14d
    jmp   .out
.nothing:
    mov   rax, -1
    xor   edx, edx
.out:
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

; parse_uint(rdi = text, rsi = length) -> rax = value, edx = status
;   status 0 = ok, 1 = empty, 2 = a character that is not a digit, 3 = larger than 4294967295
; Strict: only the characters 0-9 are accepted (no sign, no spaces).
; A leaf function: it uses only caller-saved registers.
parse_uint:
    xor   eax, eax                  ; value
    xor   ecx, ecx                  ; index
    test  rsi, rsi
    jz    .empty
    mov   r8d, 0xFFFFFFFF           ; the largest value we accept
.next:
    movzx edx, byte [rdi + rcx]
    sub   edx, '0'                  ; digit value, or a huge number if below '0'
    cmp   edx, 9
    ja    .not_digit                ; unsigned compare catches < '0' and > '9'
    imul  rax, rax, 10
    add   rax, rdx
    cmp   rax, r8
    ja    .too_big                  ; checked at every digit, so rax never overflows 64 bits
    inc   ecx
    cmp   rcx, rsi
    jb    .next
    xor   edx, edx                  ; status 0
    ret
.empty:
    xor   eax, eax
    mov   edx, 1
    ret
.not_digit:
    xor   eax, eax
    mov   edx, 2
    ret
.too_big:
    xor   eax, eax
    mov   edx, 3
    ret
