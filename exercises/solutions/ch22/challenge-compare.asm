# challenge: ask for two ability scores and say which is higher, with each modifier.
.code16
.intel_syntax noprefix
.include "real16.inc"

.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax
    mov   es, ax
    mov   ss, ax
    mov   sp, 0x7C00
    sti
    cld
    mov   ax, 0x0003
    int   0x10
.Lmain_loop:
    mov   si, offset p_first
    call16 ask_score                 # bx = a valid score: it asks again until the score is valid
    mov   [first], bx
    mov   si, offset p_second
    call16 ask_score
    mov   [second], bx

    mov   si, offset t_first
    call16 print
    mov   ax, [first]
    call16 print_summary
    mov   si, offset t_second
    call16 print
    mov   ax, [second]
    call16 print_summary
    mov   si, offset t_comma
    call16 print
    mov   ax, [first]
    cmp   ax, [second]
    mov   si, offset t_equal
    je    .Lshow
    mov   si, offset t_first_higher
    ja    .Lshow                    # the flags are still those of the cmp: mov does not change them
    mov   si, offset t_second_higher
.Lshow:
    call16 print
    jmp   .Lmain_loop

# ask_score(si = prompt) -> bx = 3..18.  Repeats until the score is valid. 'q' quits (read_number jumps to quit).
ask_score:
    mov   [cur_prompt], si
.Lask_again:
    mov   si, [cur_prompt]
    call16 print
    call16 read_number
    mov   si, offset crlf
    call16 print
    test  cx, cx
    jz    .Lask_bad
    cmp   bx, 3
    jb    .Lask_bad
    cmp   bx, 18
    ja    .Lask_bad
    ret16
.Lask_bad:
    mov   si, offset bad
    call16 print
    jmp   .Lask_again

# print_summary(ax = score): "12 (mod 0)"
print_summary:
    push  ax
    call16 print_small
    mov   si, offset t_mod
    call16 print
    pop   ax
    mov   si, offset minus_one
    cmp   ax, 8
    jbe   .Lsum_show
    mov   si, offset zero
    cmp   ax, 12
    jbe   .Lsum_show
    mov   si, offset plus_one
.Lsum_show:
    call16 print
    mov   si, offset t_close
    call16 print
    ret16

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

p_first:   .asciz "First score (3-18, q quits): "
p_second:  .asciz "Second score: "
t_first:   .asciz "First "
t_second:  .asciz ", second "
t_comma:   .asciz ": "
t_mod:     .asciz " (mod "
t_close:   .asciz ")"
t_equal:   .asciz "equal.\r\n"
t_first_higher:  .asciz "the first is higher.\r\n"
t_second_higher: .asciz "the second is higher.\r\n"
minus_one: .asciz "-1"
zero:      .asciz "0"
plus_one:  .asciz "+1"
bad:       .asciz "Score must be 3 to 18.\r\n"
erase:     .asciz "\b \b"
crlf:      .asciz "\r\n"
goodbye:   .asciz "Bye.\r\n"
first:     .word 0
second:    .word 0
cur_prompt: .word 0

.org 510
.word 0xAA55
