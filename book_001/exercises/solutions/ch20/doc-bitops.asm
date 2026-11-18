# doc-bitops.asm - Chapter 20, documentation exercise: test what the Intel manual says about TZCNT, BSF, and BT by running it.
#  1. TZCNT of 0: the manual says the result is the operand size (64) and CF is set.
#  2. BSF of 0: the manual says ZF is set and the destination is UNDEFINED (in practice it is left alone). We preload 123.
#  3. BT with a register operand: the bit number is taken MODULO the operand size (70 mod 64 = 6).
#  4. BT with a memory operand and a register bit number: the bit string is addressed beyond the operand: bit 70 is bit 6 of the
#     NEXT quadword. (That is how a bitset could be tested with one instruction; it is also slow, and why bitset_test does not use it.)
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr m_tz, "tzcnt(0) = "
defstr m_cf, ", CF = "
defstr m_bsf, "bsf(0): ZF = "
defstr m_dest, ", destination still "
defstr m_btreg, "bt reg, 70 on the word 0x40: CF = "
defstr m_btmem, "bt [mem], 70 on {0, 0x40}: CF = "
defstr m_nl, "\n"
.balign 8
two_words: .quad 0, 0x40

.text
_start:
    mov   rax, 0
    xor   r8d, r8d
    tzcnt rcx, rax
    setc  r8b                       # CF
    mov   ebx, ecx
    say   m_tz
    mov   edi, ebx
    call  write_num
    say   m_cf
    mov   edi, r8d
    call  write_num
    say   m_nl
    mov   rcx, 123
    xor   eax, eax
    xor   r9d, r9d
    bsf   rcx, rax                  # the source is 0
    setz  r9b                       # ZF
    mov   ebx, ecx
    say   m_bsf
    mov   edi, r9d
    call  write_num
    say   m_dest
    mov   edi, ebx
    call  write_num
    say   m_nl
    mov   rdx, 0x40
    mov   ecx, 70
    xor   r8d, r8d
    bt    rdx, rcx
    setc  r8b
    say   m_btreg
    mov   edi, r8d
    call  write_num
    say   m_nl
    xor   r8d, r8d
    mov   ecx, 70
    bt    qword ptr [rip + two_words], rcx
    setc  r8b
    say   m_btmem
    mov   edi, r8d
    call  write_num
    say   m_nl
    mov   eax, 60
    xor   edi, edi
    syscall
