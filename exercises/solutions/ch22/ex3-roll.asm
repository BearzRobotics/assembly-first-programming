# boot_modifier.asm: the OSE ability-modifier rule as a program that boots with no operating system.
# Type a score (3-18) and press Enter; the program prints the modifier (3-8: -1, 9-12: 0, 13-18: +1). q quits.
# Everything here is a BIOS service: INT 10h writes to the screen, INT 16h waits for a key. There is no kernel, no
# system call, no printf: just the processor in 16-bit real mode and the routines the firmware left in memory.
.code16
.intel_syntax noprefix
.include "real16.inc"            # call16 and ret16: 16-bit call and return (see that file for why)

.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax                    # ds = es = ss = 0: an offset is a physical address (the "flat" model)
    mov   es, ax
    mov   ss, ax
    mov   sp, 0x7C00                # the stack grows down from the boot sector
    sti
    cld                             # string instructions (lodsb) go forward
    mov   ax, 0x0003                # BIOS: set video mode 3 (80x25 text) - which also clears the screen
    int   0x10
    mov   si, offset banner
    call16 print

.Lmain_loop:
    mov   si, offset prompt
    call16 print
    call16 read_number               # returns bx = the number typed, cx = how many digits (cx = FFFFh: the 'r' key); exits on 'q'
    mov   si, offset crlf
    call16 print
    cmp   cx, 0xFFFF
    je    .Lmain_roll
    test  cx, cx
    jz    .Lmain_bad                # Enter with no digits
    cmp   bx, 3
    jb    .Lmain_bad
    cmp   bx, 18
    ja    .Lmain_bad
    mov   si, offset result
    call16 print
    mov   si, offset minus_one      # 3-8
    cmp   bx, 8
    jbe   .Lmain_show
    mov   si, offset zero           # 9-12
    cmp   bx, 12
    jbe   .Lmain_show
    mov   si, offset plus_one       # 13-18
    jmp   .Lmain_show
.Lmain_bad:
    mov   si, offset bad
.Lmain_show:
    call16 print
    jmp   .Lmain_loop
.Lmain_roll:
    call16 roll_3d6                  # ax = 3..18
    mov   di, ax
    mov   si, offset rolled
    call16 print
    mov   ax, di
    call16 print_small
    mov   si, offset crlf
    call16 print
    jmp   .Lmain_loop

# print(si = zero-terminated string): write it with BIOS teletype output.   Changes: ax, si   (bx is saved and restored)
# The BIOS call needs bx for the page and color, so print saves the caller's bx: read_number keeps its running total there.
print:
    push  bx
.Lprint_next:
    lodsb                           # al = [ds:si], si++
    test  al, al
    jz    .Lprint_done
    mov   ah, 0x0E
    mov   bx, 0x0007                # page 0, light grey
    int   0x10
    jmp   .Lprint_next
.Lprint_done:
    pop   bx
    ret16

# put_char(al = character): write one character.   Changes: ax   (bx is saved and restored)
put_char:
    push  bx
    mov   ah, 0x0E
    mov   bx, 0x0007
    int   0x10
    pop   bx
    ret16

# read_number(): read keys until Enter. Digits are echoed (at most two are accepted); Backspace removes the last one;
# 'q' ends the program; other keys are ignored.  Returns bx = the number, cx = the number of digits.   Changes: ax, bx, cx, dx
read_number:
    xor   bx, bx
    xor   cx, cx
.Lread_key:
    xor   ax, ax                    # BIOS keyboard: ah = 0 waits for a key; al = ASCII code, ah = scan code
    int   0x16
    cmp   al, 13                    # Enter
    je    .Lread_done
    cmp   al, 'q'
    je    quit
    cmp   al, 'r'
    je    .Lread_roll
    cmp   al, 8                     # Backspace
    je    .Lread_back
    cmp   al, '0'
    jb    .Lread_key
    cmp   al, '9'
    ja    .Lread_key
    cmp   cx, 2
    jae   .Lread_key                # already two digits: ignore
    call16 put_char                  # echo the digit
    sub   al, '0'
    xor   ah, ah
    imul  bx, bx, 10                # number = number * 10 + digit
    add   bx, ax
    inc   cx
    jmp   .Lread_key
.Lread_back:
    test  cx, cx
    jz    .Lread_key
    dec   cx
    mov   ax, bx                    # number = number / 10 (drop the last digit)
    xor   dx, dx
    mov   bx, 10
    div   bx
    mov   bx, ax
    mov   si, offset erase          # backspace, space, backspace: move left, blank the digit, move left again
    call16 print
    jmp   .Lread_key
.Lread_done:
    ret16
.Lread_roll:
    mov   cx, 0xFFFF                # the signal for main: not a number, a roll
    ret16

# next_random(): ax = a 16-bit pseudo-random number (a linear congruential generator: state = state * 25173 + 13849)
next_random:
    mov   ax, [rng]
    mov   dx, 25173
    mul   dx                        # dx:ax = ax * 25173; keep ax (the low 16 bits)
    add   ax, 13849
    mov   [rng], ax
    ret16

# roll_3d6(): ax = the sum of three dice. Uses the HIGH byte of each random number (the low bits of this generator are weak).
roll_3d6:
    push  bx
    push  cx
    xor   bx, bx
    mov   cx, 3
.Lroll_next:
    call16 next_random
    mov   al, ah                    # the high byte, 0..255
    xor   ah, ah
    mov   dl, 6
    div   dl                        # al = quotient, ah = remainder 0..5
    mov   al, ah
    xor   ah, ah
    inc   ax                        # 1..6
    add   bx, ax
    dec   cx
    jnz   .Lroll_next
    mov   ax, bx
    pop   cx
    pop   bx
    ret16

# print_small(ax = 0..99): print it in decimal.   Changes: ax, dx
print_small:
    push  bx
    xor   dx, dx
    mov   bx, 10
    div   bx                        # ax = tens, dx = ones
    test  ax, ax
    jz    .Lsmall_ones
    add   al, '0'
    call16 put_char
.Lsmall_ones:
    mov   al, dl
    add   al, '0'
    call16 put_char
    pop   bx
    ret16

quit:
    mov   si, offset goodbye
    call16 print
.Lquit_halt:
    hlt
    jmp   .Lquit_halt

banner:    .asciz "OSE ability modifier - boot sector edition\r\n"
prompt:    .asciz "Score (3-18, r rolls, q quits): "
result:    .asciz "Modifier: "
minus_one: .asciz "-1\r\n"
zero:      .asciz "0\r\n"
plus_one:  .asciz "+1\r\n"
bad:       .asciz "Score must be 3 to 18.\r\n"
erase:     .asciz "\b \b"
crlf:      .asciz "\r\n"
goodbye:   .asciz "Bye.\r\n"
rolled:    .asciz "Rolled 3d6: "
rng:       .word 0

.org 510
.word 0xAA55
