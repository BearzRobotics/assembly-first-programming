# ex5-parallel-arrays.asm - Chapter 7, exercise 5: two arrays, one idea.
# hp[i] and hp_max[i] describe character i. Loop 1 heals every character by 1 without passing its maximum;
# loop 2 adds up the hit points. Exit status = the total (8 + 6 + 11 = 25).
#
# Notice what each loop reads: loop 1 needs BOTH arrays, loop 2 needs ONLY hp.
.intel_syntax noprefix
.globl _start

.data
hp:      .long 8, 5, 11
hp_max:  .long 8, 8, 11
.equ count, (hp_max - hp) / 4

.text
_start:
    xor   ecx, ecx                      # i = 0
heal:
    cmp   ecx, offset count
    jae   healed
    mov   eax, [hp + rcx*4]
    cmp   eax, [hp_max + rcx*4]         # already at the maximum?
    jae   next
    inc   eax
    mov   [hp + rcx*4], eax
next:
    inc   ecx
    jmp   heal
healed:
    xor   ecx, ecx
    xor   edi, edi                      # total
sum:
    cmp   ecx, offset count
    jae   done
    add   edi, [hp + rcx*4]             # only the hp array is touched
    inc   ecx
    jmp   sum
done:
    mov   eax, 60                       # exit(total)
    syscall
