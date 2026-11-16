# io_functions.inc - the code of the input/output helpers for the OSE character manager.
# This ONE file is used in two ways:
#   * pasted into a program with .include "io.inc" (Chapters 10-12), or
#   * assembled on its own as io.asm, an object file that is linked in (Chapter 20).
#
# Everything follows the System V AMD64 calling convention (Chapter 9):
#   arguments rdi, rsi, rdx, rcx, r8, r9; results rax (and rdx); callee-saved rbx rbp r12-r15.

.intel_syntax noprefix

.text

# write_buf(rdi = address, rsi = length) -> rax = bytes written, or -errno
write_buf:
.ifdef CHECKED_OUTPUT
    # The finished program (Chapter 22) must not lose output silently. This version writes EVERYTHING (write_all loops over
    # partial writes) and, if the write fails, calls output_failed, which the including program defines and which never
    # returns. It needs file.inc (for write_all). Assemble with  --defsym CHECKED_OUTPUT=1.
    push  rbx
    mov   rbx, rsi                  # the length: the result of write_buf is the number of bytes written
    mov   rdx, rsi
    mov   rsi, rdi
    mov   edi, 1
    call  write_all
    test  rax, rax
    jnz   output_failed
    mov   rax, rbx
    pop   rbx
    ret
.else
    mov   rdx, rsi
    mov   rsi, rdi
    mov   edi, 1
    mov   eax, 1
    syscall
    ret
.endif

# strlen(rdi = zero-terminated string) -> rax = length
strlen:
    xor   eax, eax
.Lstrlen_scan:
    cmp   byte ptr [rdi + rax], 0
    je    .Lstrlen_done
    inc   rax
    jmp   .Lstrlen_scan
.Lstrlen_done:
    ret

# write_z(rdi = zero-terminated string)
write_z:
    push  rdi
    call  strlen
    pop   rdi
    mov   rsi, rax
    jmp   write_buf

# write_p(rdi = length-prefixed string)
write_p:
    movzx esi, byte ptr [rdi]
    inc   rdi
    jmp   write_buf

# write_num(edi = unsigned number): print it in decimal
write_num:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 16
    lea   rsi, [rsp + 16]
    mov   eax, edi
    mov   ecx, 10
.Lwrite_num_digit:
    xor   edx, edx
    div   ecx
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .Lwrite_num_digit
    lea   rdx, [rsp + 16]
    sub   rdx, rsi
    mov   rdi, rsi
    mov   rsi, rdx
    call  write_buf
    leave
    ret

# write_num_pad(edi = unsigned number, esi = width): print the number right-aligned in `width` columns
# (padded with spaces on the left; a number wider than `width` is printed in full)
write_num_pad:
    push  rbx
    push  r12
    sub   rsp, 8                    # [rsp] holds one space character; also keeps rsp aligned
    mov   ebx, edi                  # the number
    mov   r12d, esi                 # the width
    mov   eax, ebx
    mov   ecx, 1                    # ecx = how many digits the number has
    mov   r8d, 10
.Lwrite_num_pad_count:
    cmp   eax, 10
    jb    .Lwrite_num_pad_counted
    xor   edx, edx
    div   r8d
    inc   ecx
    jmp   .Lwrite_num_pad_count
.Lwrite_num_pad_counted:
    sub   r12d, ecx                 # r12 = spaces needed
    jbe   .Lwrite_num_pad_print     # width <= digits: no padding (unsigned: also catches "negative")
    mov   byte ptr [rsp], ' '
.Lwrite_num_pad_pad:
    mov   rdi, rsp
    mov   esi, 1
    call  write_buf
    dec   r12d
    jnz   .Lwrite_num_pad_pad
.Lwrite_num_pad_print:
    mov   edi, ebx
    call  write_num
    add   rsp, 8
    pop   r12
    pop   rbx
    ret

# read_line(rdi = buffer, rsi = capacity) -> rax = bytes stored, or -1 at end of input
#                                            edx = 1 if the line was longer than the capacity
# Reads one line from standard input (up to and including the newline). The newline is NOT stored.
# At most `capacity` bytes are stored; the rest of a longer line is read and discarded, so the
# next call starts at the next line. The buffer is not zero-terminated: use the returned length.
# End of input after some characters (no final newline) still returns those characters;
# end of input with nothing read returns -1.
read_line:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8                    # [rsp] = a one-byte local buffer; also keeps rsp 16-aligned
    mov   rbx, rdi                  # rbx = caller's buffer
    mov   r12, rsi                  # r12 = capacity
    xor   r13d, r13d                # r13 = bytes stored so far
    xor   r14d, r14d                # r14 = 1 if we had to drop bytes
    xor   r15d, r15d                # r15 = 1 once we have read any byte at all
.Lread_line_next_byte:
    xor   eax, eax                  # read(0, rsp, 1)
    xor   edi, edi
    mov   rsi, rsp
    mov   edx, 1
    syscall
    test  rax, rax
    jle   .Lread_line_end_of_input  # 0 = end of input, negative = error
    mov   r15d, 1
    movzx eax, byte ptr [rsp]
    cmp   al, 10
    je    .Lread_line_have_line     # newline ends the line
    cmp   r13, r12
    jae   .Lread_line_drop          # buffer full
    mov   [rbx + r13], al
    inc   r13
    jmp   .Lread_line_next_byte
.Lread_line_drop:
    mov   r14d, 1
    jmp   .Lread_line_next_byte
.Lread_line_end_of_input:
    test  r15d, r15d
    jz    .Lread_line_nothing
.Lread_line_have_line:
    mov   rax, r13
    mov   edx, r14d
    jmp   .Lread_line_out
.Lread_line_nothing:
    mov   rax, -1
    xor   edx, edx
.Lread_line_out:
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# parse_uint(rdi = text, rsi = length) -> rax = value, edx = status
#   status 0 = ok, 1 = empty, 2 = a character that is not a digit, 3 = larger than 4294967295
# Strict: only the characters 0-9 are accepted (no sign, no spaces).
# A leaf function: it uses only caller-saved registers.
parse_uint:
    xor   eax, eax                  # value
    xor   ecx, ecx                  # index
    test  rsi, rsi
    jz    .Lparse_uint_empty
    mov   r8d, 0xFFFFFFFF           # the largest value we accept
.Lparse_uint_next:
    movzx edx, byte ptr [rdi + rcx]
    sub   edx, '0'                  # digit value, or a huge number if below '0'
    cmp   edx, 9
    ja    .Lparse_uint_not_digit    # unsigned compare catches < '0' and > '9'
    imul  rax, rax, 10
    add   rax, rdx
    cmp   rax, r8
    ja    .Lparse_uint_too_big      # checked at every digit, so rax never overflows 64 bits
    inc   ecx
    cmp   rcx, rsi
    jb    .Lparse_uint_next
    xor   edx, edx                  # status 0
    ret
.Lparse_uint_empty:
    xor   eax, eax
    mov   edx, 1
    ret
.Lparse_uint_not_digit:
    xor   eax, eax
    mov   edx, 2
    ret
.Lparse_uint_too_big:
    xor   eax, eax
    mov   edx, 3
    ret
