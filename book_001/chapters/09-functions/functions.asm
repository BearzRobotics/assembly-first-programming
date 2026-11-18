# functions.asm - the System V AMD64 calling convention in practice.
#   arguments: rdi, rsi, rdx, rcx, r8, r9     return value: rax
#   a function may freely change rax, rcx, rdx, rsi, rdi, r8-r11 (caller-saved)
#   a function must preserve rbx, rbp, r12-r15 and rsp (callee-saved)
# Build: make    Run: ./functions; echo $?   (expect 2: the sum of the six modifiers)
.intel_syntax noprefix

.globl _start

.data
scores: .byte 10, 12, 14, 9, 15, 11

.text

# sum_bytes(rdi = address, rsi = count)  ->  eax = total
# A "leaf" function: it calls nothing, and uses only caller-saved registers.
sum_bytes:
    xor   eax, eax
    xor   ecx, ecx
.Lsum_bytes_next:
    movzx edx, byte ptr [rdi + rcx]
    add   eax, edx
    inc   ecx
    cmp   rcx, rsi
    jb    .Lsum_bytes_next
    ret

# modifier(edi = score)  ->  eax = -1, 0, or +1   (this book's simplified rule)
modifier:
    xor   eax, eax                  # assume 0
    cmp   edi, 13
    jae   .Lmodifier_high
    cmp   edi, 9
    jae   .Lmodifier_done           # 9..12 -> 0
    mov   eax, -1                   # below 9
    ret
.Lmodifier_high:
    mov   eax, 1
.Lmodifier_done:
    ret

# total_modifiers(rdi = address of six scores)  ->  eax = sum of their modifiers
# Uses callee-saved registers, so it saves them first and restores them before returning.
total_modifiers:
    push  rbx                       # save the caller's rbx
    push  r12                       # save the caller's r12
    sub   rsp, 8                    # keep rsp 16-aligned for the calls below (entry: rsp+8 is a multiple of 16; two pushes + 8 keep it so)
    mov   rbx, rdi                  # rbx = pointer (survives the calls to modifier)
    xor   r12d, r12d                # r12 = running total
    xor   ecx, ecx
.Ltotal_modifiers_next:
    push  rcx                       # rcx is caller-saved: modifier may change it
    sub   rsp, 8                    # (alignment again)
    movzx edi, byte ptr [rbx + rcx]
    call  modifier
    add   rsp, 8
    pop   rcx
    add   r12d, eax
    inc   ecx
    cmp   ecx, 6
    jb    .Ltotal_modifiers_next
    mov   eax, r12d                 # return value
    add   rsp, 8
    pop   r12                       # restore, in reverse order
    pop   rbx
    ret

_start:
    mov   rdi, offset scores
    mov   esi, 6
    call  sum_bytes                 # eax = 71
    mov   r13d, eax                 # r13 is callee-saved: it survives the next call

    mov   ebx, 0xBBBB               # marker values: total_modifiers uses rbx and r12
    mov   r12d, 0xCCCC              # internally, but must give them back unchanged
    mov   rdi, offset scores
    call  total_modifiers           # eax = 2
    mov   edi, eax                  # exit status = 2.  In the debugger: rbx, r12, r13 still hold 0xBBBB, 0xCCCC, 71
after_call:
    mov   eax, 60
    syscall
