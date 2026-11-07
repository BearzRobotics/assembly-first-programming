# ansi.asm - colour and cursor movement with escape sequences, but only when standard output is a terminal.
# Build: make    Run: ./ansi        See the raw bytes:  script -qc ./ansi /dev/null | cat -v
.intel_syntax noprefix

.globl _start

.data
# \033 is the ESC character (byte 27). "ESC [" starts a control sequence; the letter at the end says what it does.
fancy:  .ascii "\033[1;31mRED AND BOLD\033[0m, then \033[32mgreen\033[0m, then normal.\n"
        .ascii "ABC\033[2DX\033[2C|\n"        # print ABC, move the cursor left 2, print X, move right 2, print |
.equ fancy_len, . - fancy
plain:  .ascii "RED AND BOLD, then green, then normal.\nAXC |\n"
.equ plain_len, . - plain

.bss
termios: .skip 64                   # room for the terminal settings that ioctl fills in

.text
_start:
    mov   eax, 16                   # ioctl(1, TCGETS, &termios): "what are the settings of this terminal?"
    mov   edi, 1                    # file descriptor 1 = standard output
    mov   esi, 0x5401               # TCGETS
    lea   rdx, [rip + termios]
    syscall                         # rax = 0 if fd 1 is a terminal, a negative error (-ENOTTY) if it is not
    test  rax, rax
    jnz   .L_start_plain

    mov   eax, 1                    # a terminal: send the escape sequences
    mov   edi, 1
    mov   rsi, offset fancy
    mov   edx, offset fancy_len
    syscall
    jmp   .L_start_done
.L_start_plain:
    mov   eax, 1                    # a file or a pipe: send plain text, without the escapes
    mov   edi, 1
    mov   rsi, offset plain
    mov   edx, offset plain_len
    syscall
.L_start_done:
    mov   eax, 60
    xor   edi, edi
    syscall
