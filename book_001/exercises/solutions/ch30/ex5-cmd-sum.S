# ex5-cmd-sum.S - Chapter 30, exercise 5: cmd.S with one more command, `sum A B` (two decimal numbers: their sum).
# (The rest is cmd.S.)  Original header: Chapter 30: a command interface over the serial port, on QEMU's RISC-V "virt" machine, with no operating system.
#   help           list the commands
#   mod N          the OSE ability modifier of a score (the Chapter 5 rule: 3-8 is -1, 9-12 is 0, 13-18 is +1)
#   peek ADDR      read the byte at a (hexadecimal) address: RAM, or a device register
#   time           read the machine's clock (the CLINT "mtime" register)
#   quit           power the machine off
# The program runs in machine mode (the highest privilege level), started by QEMU with -bios none.

        .include "serial.inc"          # the serial port, text and number helpers (and the constants UART, FINISHER, MTIME)
        .equ    LINE_MAX,   64

        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        la      t0, trap                 # where the processor jumps on an exception (an access fault, for instance)
        csrw    mtvec, t0
        la      a0, banner
        call    puts
main_loop:
        la      sp, __stack_top          # (also where the trap handler resumes: forget whatever was half done)
        la      a0, prompt
        call    puts
        la      a0, line
        li      a1, LINE_MAX
        call    read_line
        la      s0, line
        lbu     t0, 0(s0)
        beqz    t0, main_loop            # an empty line

        mv      a0, s0
        la      a1, w_help
        call    match
        bnez    a0, cmd_help
        mv      a0, s0
        la      a1, w_mod
        call    match
        bnez    a0, cmd_mod
        mv      a0, s0
        la      a1, w_peek
        call    match
        bnez    a0, cmd_peek
        mv      a0, s0
        la      a1, w_time
        call    match
        bnez    a0, cmd_time
        mv      a0, s0
        la      a1, w_sum
        call    match
        bnez    a0, cmd_sum
        mv      a0, s0
        la      a1, w_quit
        call    match
        bnez    a0, cmd_quit
        la      a0, m_unknown
        call    puts
        j       main_loop

cmd_help:
        la      a0, m_help
        call    puts
        j       main_loop

# mod N: a0 = the text after the word
cmd_mod:
        call    parse_dec                # a0 = value, a1 = 0 if the text was a whole number
        bnez    a1, 1f
        li      t0, 3
        blt     a0, t0, 1f
        li      t0, 18
        bgt     a0, t0, 1f
        mv      s1, a0
        la      a0, m_modifier
        call    puts
        li      t0, 8
        ble     s1, t0, 2f               # 3..8
        li      t0, 12
        ble     s1, t0, 3f               # 9..12
        la      a0, s_plus1
        j       4f
2:      la      a0, s_minus1
        j       4f
3:      la      a0, s_zero
4:      call    puts
        j       main_loop
1:      la      a0, m_badscore
        call    puts
        j       main_loop

# peek ADDR
cmd_peek:
        call    parse_hex
        bnez    a1, 1f
        lbu     s1, 0(a0)                # an unmapped address makes the processor trap: see "trap" below
        mv      a0, s1
        li      a1, 2
        call    print_hex
        li      a0, 10
        call    put_char
        j       main_loop
1:      la      a0, m_badaddr
        call    puts
        j       main_loop

cmd_time:
        li      t0, MTIME
        ld      a0, 0(t0)
        call    print_dec
        li      a0, 10
        call    put_char
        j       main_loop

# sum A B: parse_dec insists that the WHOLE text is one number, so find the space between the numbers first
cmd_sum:
        mv      s2, a0                   # s2 = text of the first number
        mv      t0, a0
1:      lbu     t1, 0(t0)
        beqz    t1, 9f                   # no second number
        li      t2, 32
        beq     t1, t2, 2f
        addi    t0, t0, 1
        j       1b
2:      sb      zero, 0(t0)              # end the first number here ...
        addi    a0, t0, 1                # ... and the second one starts after the space(s)
3:      lbu     t1, 0(a0)
        li      t2, 32
        bne     t1, t2, 4f
        addi    a0, a0, 1
        j       3b
4:      call    parse_dec                # the second number
        bnez    a1, 9f
        mv      s3, a0
        mv      a0, s2
        call    parse_dec                # the first number
        bnez    a1, 9f
        add     a0, a0, s3
        call    print_dec
        li      a0, 10
        call    put_char
        j       main_loop
9:      la      a0, m_badsum
        call    puts
        j       main_loop

cmd_quit:
        la      a0, m_bye
        call    puts
poweroff:
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
1:      wfi
        j       1b

# The trap handler. The processor arrives here, in machine mode, on an exception: mcause says which (5 = load access
# fault), mepc is the address of the instruction that failed, mtval is the bad address. We report, and go back to the prompt.
        .balign 4
trap:
        la      sp, __stack_top
        la      a0, m_fault
        call    puts
        csrr    a0, mcause
        call    print_dec
        la      a0, m_at
        call    puts
        csrr    a0, mepc
        li      a1, 8
        call    print_hex
        la      a0, m_addr
        call    puts
        csrr    a0, mtval
        li      a1, 16
        call    print_hex
        li      a0, 10
        call    put_char
        la      t0, main_loop            # do not return to the failed instruction: restart at the prompt
        csrw    mepc, t0
        mret

        .section .rodata
banner:     .asciz "OSE on RISC-V. Type help.\n"
prompt:     .asciz "> "
w_help:     .asciz "help"
w_mod:      .asciz "mod"
w_peek:     .asciz "peek"
w_time:     .asciz "time"
w_quit:     .asciz "quit"
w_sum:      .asciz "sum"
m_badsum:   .asciz "sum needs two whole numbers.\n"
m_help:     .asciz "Commands: help, mod N, peek ADDR, time, quit\n"
m_unknown:  .asciz "Unknown command. Type help.\n"
m_modifier: .asciz "Modifier: "
s_minus1:   .asciz "-1\n"
s_zero:     .asciz "0\n"
s_plus1:    .asciz "+1\n"
m_badscore: .asciz "Score must be 3 to 18.\n"
m_badaddr:  .asciz "Address must be hexadecimal.\n"
m_bye:      .asciz "Bye.\n"
m_fault:    .asciz "Fault: mcause="
m_at:       .asciz " at "
m_addr:     .asciz ", address "

        .section .bss
line:       .skip   LINE_MAX
