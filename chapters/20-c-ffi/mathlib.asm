# mathlib.asm: functions written in assembly, to be CALLED FROM C. The C prototypes are in mathlib.h.
.intel_syntax noprefix

.globl sum_ints
.globl clamp
.globl min_max
.globl count_above

.text
# long sum_ints(const int *values, size_t count)       rdi = values, rsi = count; result in rax
# A leaf function: only caller-saved registers, so nothing to save.
sum_ints:
    xor   eax, eax                  # total (64-bit, so many ints cannot overflow it)
    xor   ecx, ecx
.Lsum_ints_next:
    cmp   rcx, rsi
    jae   .Lsum_ints_done
    movsxd rdx, dword ptr [rdi + rcx*4]   # C's int is 32 bits and signed: sign-extend to 64
    add   rax, rdx
    inc   rcx
    jmp   .Lsum_ints_next
.Lsum_ints_done:
    ret

# int clamp(int x, int low, int high)                  edi, esi, edx; result in eax
clamp:
    mov   eax, edi
    cmp   eax, esi
    cmovl eax, esi                  # signed: below low -> low
    cmp   eax, edx
    cmovg eax, edx                  # above high -> high
    ret

# struct min_max { long min; long max; }  min_max(const long *values, size_t count)
# A 16-byte struct of two integers comes back in rax:rdx (the first eightbyte in rax, the second in rdx).
# Precondition: count >= 1.
min_max:
    mov   rax, [rdi]                # min so far
    mov   rdx, rax                  # max so far
    mov   rcx, 1
.Lmin_max_next:
    cmp   rcx, rsi
    jae   .Lmin_max_done
    mov   r8, [rdi + rcx*8]
    cmp   r8, rax
    cmovl rax, r8
    cmp   r8, rdx
    cmovg rdx, r8
    inc   rcx
    jmp   .Lmin_max_next
.Lmin_max_done:
    ret

# size_t count_above(const int *values, size_t count, int limit)    uses rbx (callee-saved), so it saves it
count_above:
    push  rbx                       # rbx belongs to our caller: save it, restore it before ret
    xor   eax, eax                  # how many
    xor   ebx, ebx                  # index (we use rbx on purpose, to show the save and restore)
.Lcount_above_next:
    cmp   rbx, rsi
    jae   .Lcount_above_done
    cmp   [rdi + rbx*4], edx
    jle   .Lcount_above_skip
    inc   rax
.Lcount_above_skip:
    inc   rbx
    jmp   .Lcount_above_next
.Lcount_above_done:
    pop   rbx
    ret
