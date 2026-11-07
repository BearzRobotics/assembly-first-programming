# report.asm: print a one-line report, then exit with status 0 if it was written. Used in a script: ./report > report.txt && echo done
.intel_syntax noprefix
.globl _start

.data
text: .ascii "report: 3 characters saved\n"
.equ text_len, . - text

.text
_start:
    mov   eax, 1                    # write(1, text, text_len)
    mov   edi, 1
    lea   rsi, [rip + text]
    mov   edx, offset text_len
    syscall
    mov   edi, 0                    # status 0 ...
    cmp   rax, offset text_len      # FIX: ... but only if every byte was written. A negative rax is -errno; a short write is a failure too
    je    .L_start_exit
    mov   edi, 1
.L_start_exit:
    mov   eax, 60                   # exit(status)
    syscall
