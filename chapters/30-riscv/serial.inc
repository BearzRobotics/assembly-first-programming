# serial.inc - the small library of Chapter 30: the NS16550 serial port on QEMU's RISC-V "virt" machine, and text helpers.
# Include it AFTER your own code (it switches sections: .text, then .rodata). All functions follow the RISC-V calling
# convention: arguments in a0-a7, results in a0 (and a1), t0-t6 and a0-a7 may be changed, s0-s11 and sp are preserved,
# and a function that calls another saves ra.
        .equ    UART,       0x10000000   # NS16550: +0 data, +5 line status (bit 0: byte received, bit 5: can send)
        .equ    FINISHER,   0x100000     # "test finisher": writing 0x5555 powers the machine off, 0x3333 reports a failure
        .equ    MTIME,      0x0200bff8   # CLINT: a 64-bit counter that ticks 10,000,000 times a second

        .text
# get_char() -> a0 = the next byte received (waits for it)
get_char:
        li      t0, UART
1:      lbu     t1, 5(t0)                # line status register
        andi    t1, t1, 1                # DR: a received byte is waiting
        beqz    t1, 1b
        lbu     a0, 0(t0)
        ret

# put_char(a0 = byte)
put_char:
        li      t0, UART
1:      lbu     t1, 5(t0)
        andi    t1, t1, 0x20             # THRE: the transmitter can take another byte
        beqz    t1, 1b
        sb      a0, 0(t0)
        ret

# puts(a0 = address of a zero-terminated string)
puts:
        addi    sp, sp, -16
        sd      ra, 8(sp)
        sd      s0, 0(sp)
        mv      s0, a0
1:      lbu     a0, 0(s0)
        beqz    a0, 2f
        call    put_char
        addi    s0, s0, 1
        j       1b
2:      ld      ra, 8(sp)
        ld      s0, 0(sp)
        addi    sp, sp, 16
        ret

# read_line(a0 = buffer, a1 = size) -> a0 = length. Echoes what is typed, handles backspace, ends at Enter, adds the zero.
read_line:
        addi    sp, sp, -32
        sd      ra, 24(sp)
        sd      s0, 16(sp)
        sd      s1, 8(sp)
        sd      s2, 0(sp)
        mv      s0, a0                   # s0 = buffer
        addi    s1, a1, -1               # s1 = room for characters (one byte is kept for the zero)
        li      s2, 0                    # s2 = length so far
1:      call    get_char
        li      t0, 13
        beq     a0, t0, 9f               # carriage return: end of line
        li      t0, 10
        beq     a0, t0, 9f               # newline
        li      t0, 8
        beq     a0, t0, 5f               # backspace
        li      t0, 127
        beq     a0, t0, 5f               # delete
        li      t0, 32
        blt     a0, t0, 1b               # ignore other control characters
        bge     s2, s1, 1b               # line full
        add     t1, s0, s2
        sb      a0, 0(t1)
        addi    s2, s2, 1
        call    put_char                 # echo (a0 still holds the character)
        j       1b
5:      beqz    s2, 1b
        addi    s2, s2, -1
        la      a0, m_erase
        call    puts
        j       1b
9:      add     t1, s0, s2
        sb      zero, 0(t1)
        li      a0, 10
        call    put_char
        mv      a0, s2
        ld      ra, 24(sp)
        ld      s0, 16(sp)
        ld      s1, 8(sp)
        ld      s2, 0(sp)
        addi    sp, sp, 32
        ret

# match(a0 = text, a1 = keyword) -> a0 = the text after the keyword and the spaces that follow it, or 0 if the text does not begin
# with the keyword as a whole word.
match:
1:      lbu     t0, 0(a1)
        beqz    t0, 2f                   # the keyword is used up
        lbu     t1, 0(a0)
        bne     t0, t1, 9f
        addi    a0, a0, 1
        addi    a1, a1, 1
        j       1b
2:      lbu     t1, 0(a0)                # next in the text: the end, or a space
        beqz    t1, 3f
        li      t2, 32
        bne     t1, t2, 9f
3:      lbu     t1, 0(a0)                # skip the spaces
        li      t2, 32
        bne     t1, t2, 4f
        addi    a0, a0, 1
        j       3b
4:      ret
9:      li      a0, 0
        ret

# parse_dec(a0 = text) -> a0 = value, a1 = 0 if the whole text was 1 to 18 decimal digits, else 1
parse_dec:
        li      a2, 0                    # value
        li      a3, 0                    # number of digits
        li      t3, 10
1:      lbu     t0, 0(a0)
        addi    t1, t0, -48
        li      t2, 9
        bgtu    t1, t2, 2f               # (unsigned: also catches characters below '0')
        mul     a2, a2, t3
        add     a2, a2, t1
        addi    a3, a3, 1
        addi    a0, a0, 1
        j       1b
2:      bnez    t0, 9f                   # stopped at something that is neither a digit nor the end
        beqz    a3, 9f                   # no digits
        li      t2, 18
        bgt     a3, t2, 9f               # too many for 64 bits
        mv      a0, a2
        li      a1, 0
        ret
9:      li      a0, 0
        li      a1, 1
        ret

# parse_hex(a0 = text) -> a0 = value, a1 = 0 if the whole text was 1 to 16 hex digits (after an optional 0x), else 1
parse_hex:
        li      a2, 0
        li      a3, 0
        lbu     t0, 0(a0)
        li      t1, 48                   # '0'
        bne     t0, t1, 1f
        lbu     t0, 1(a0)
        li      t1, 120                  # 'x'
        bne     t0, t1, 1f
        addi    a0, a0, 2
1:      lbu     t0, 0(a0)
        addi    t1, t0, -48
        li      t2, 9
        bleu    t1, t2, 3f               # 0-9
        ori     t1, t0, 32               # fold A-F to a-f
        addi    t1, t1, -97
        li      t2, 5
        bgtu    t1, t2, 2f               # not a hex digit
        addi    t1, t1, 10
3:      slli    a2, a2, 4
        add     a2, a2, t1
        addi    a3, a3, 1
        addi    a0, a0, 1
        j       1b
2:      bnez    t0, 9f
        beqz    a3, 9f
        li      t2, 16
        bgt     a3, t2, 9f
        mv      a0, a2
        li      a1, 0
        ret
9:      li      a0, 0
        li      a1, 1
        ret

# print_dec(a0 = a signed number)
print_dec:
        addi    sp, sp, -48
        sd      ra, 40(sp)
        sd      s0, 32(sp)
        mv      s0, a0
        bgez    s0, 1f
        li      a0, 45                   # '-'
        call    put_char
        neg     s0, s0
1:      addi    t3, sp, 31               # fill a 24-byte buffer from its end
        sb      zero, 0(t3)
        li      t5, 10
2:      remu    t4, s0, t5
        divu    s0, s0, t5
        addi    t4, t4, 48
        addi    t3, t3, -1
        sb      t4, 0(t3)
        bnez    s0, 2b
        mv      a0, t3
        call    puts
        ld      ra, 40(sp)
        ld      s0, 32(sp)
        addi    sp, sp, 48
        ret

# print_hex(a0 = value, a1 = number of digits, 1 to 16): prints 0x and then that many hex digits
print_hex:
        addi    sp, sp, -32
        sd      ra, 24(sp)
        sd      s0, 16(sp)
        sd      s1, 8(sp)
        mv      s0, a0
        mv      s1, a1
        li      a0, 48
        call    put_char
        li      a0, 120
        call    put_char
1:      addi    s1, s1, -1               # next digit, from the most significant
        slli    t0, s1, 2
        srl     t1, s0, t0
        andi    t1, t1, 15
        li      t2, 10
        blt     t1, t2, 2f
        addi    t1, t1, 39               # 'a' - '0' - 10
2:      addi    a0, t1, 48
        call    put_char
        bnez    s1, 1b
        ld      ra, 24(sp)
        ld      s0, 16(sp)
        ld      s1, 8(sp)
        addi    sp, sp, 32
        ret


        .section .rodata
m_erase:    .asciz "\b \b"
