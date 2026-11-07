# Independent challenge: wc - print the lines, words, and bytes of every file named on the command line, and a total
# when there is more than one file.   ./wc FILE...         output per file:  LINES WORDS BYTES NAME
# A file that cannot be opened is reported on standard error, the other files are still counted, and the exit status is 1.
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ challenge-wc.asm -o x.o && ld -o wc x.o
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "file.inc"

.equ BUFSZ, 4096

.data
usage_msg: .asciz "usage: wc FILE...\n"
e_open: .asciz "wc: cannot open "
e_read: .asciz "wc: cannot read "
e_colon: .asciz ": "
e_nl: .asciz "\n"
defstr sep, " "
defstr nl, "\n"
defstr total_word, "total\n"

.bss
buf: .skip BUFSZ
tot_lines: .skip 8
tot_words: .skip 8
tot_bytes: .skip 8

.text
# count_file(rdi = path) -> rax = 0, or -errno (after printing the message); rdx = which message: 0 = open, 1 = read
# Prints "LINES WORDS BYTES NAME" and adds to the totals.
count_file:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 24                   # [rsp] = bytes, [rsp+8] = lines, [rsp+16] = words
    mov   r12, rdi                  # r12 = the path
    xor   esi, esi
    xor   edx, edx
    call  file_open
    test  rax, rax
    js    .Lcount_file_open_failed
    mov   ebx, eax                  # ebx = fd
    mov   qword ptr [rsp], 0
    mov   qword ptr [rsp + 8], 0
    mov   qword ptr [rsp + 16], 0
    xor   r15d, r15d                # r15 = 1 while inside a word
.Lcount_file_read:
    xor   eax, eax
    mov   edi, ebx
    lea   rsi, [rip + buf]
    mov   edx, BUFSZ
    syscall
    test  rax, rax
    js    .Lcount_file_read_failed
    jz    .Lcount_file_done
    add   [rsp], rax
    xor   ecx, ecx
    lea   r13, [rip + buf]
.Lcount_file_scan:
    movzx edx, byte ptr [r13 + rcx]
    cmp   dl, 10
    jne   .Lcount_file_not_nl
    inc   qword ptr [rsp + 8]
.Lcount_file_not_nl:
    cmp   dl, ' '
    je    .Lcount_file_space
    lea   esi, [rdx - 9]
    cmp   esi, 4
    jbe   .Lcount_file_space
    test  r15d, r15d
    jnz   .Lcount_file_next
    inc   qword ptr [rsp + 16]
    mov   r15d, 1
    jmp   .Lcount_file_next
.Lcount_file_space:
    xor   r15d, r15d
.Lcount_file_next:
    inc   rcx
    cmp   rcx, rax
    jb    .Lcount_file_scan
    jmp   .Lcount_file_read
.Lcount_file_done:
    mov   edi, ebx
    call  file_close
    mov   rdi, [rsp + 8]            # lines
    add   [rip + tot_lines], rdi
    call  write_num
    say   sep
    mov   rdi, [rsp + 16]           # words
    add   [rip + tot_words], rdi
    call  write_num
    say   sep
    mov   rdi, [rsp]                # bytes
    add   [rip + tot_bytes], rdi
    call  write_num
    say   sep
    mov   rdi, r12
    call  write_z
    say   nl
    xor   eax, eax
    jmp   .Lcount_file_out
.Lcount_file_read_failed:
    mov   r14, rax
    mov   edi, ebx
    call  file_close
    mov   rax, r14
    mov   edx, 1
    jmp   .Lcount_file_out
.Lcount_file_open_failed:
    xor   edx, edx
.Lcount_file_out:
    add   rsp, 24
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

_start:
    mov   r12, [rsp]                # r12 = argc
    cmp   r12, 2
    jb    .L_start_usage
    lea   r13, [rsp + 16]           # r13 = address of argv[1]
    xor   r14d, r14d                # r14 = number of files that failed
    mov   r15d, 1                   # r15 = index of the argument being counted
.L_start_next_file:
    cmp   r15, r12
    jae   .L_start_all_done
    mov   rdi, [r13 + r15*8 - 8]    # argv[r15]
    mov   rbx, rdi
    call  count_file
    test  rax, rax
    jns   .L_start_counted
    inc   r14
    mov   rbp, rax
    lea   rcx, [rip + e_open]
    lea   rax, [rip + e_read]
    test  edx, edx
    cmovnz rcx, rax
    mov   rdi, rcx
    call  write_err_z
    mov   rdi, rbx
    call  write_err_z
    lea   rdi, [rip + e_colon]
    call  write_err_z
    mov   rdi, rbp
    neg   rdi
    call  errno_name
    mov   rdi, rax
    call  write_err_z
    lea   rdi, [rip + e_nl]
    call  write_err_z
.L_start_counted:
    inc   r15
    jmp   .L_start_next_file
.L_start_all_done:
    cmp   r12, 3
    jb    .L_start_status
    mov   rdi, [rip + tot_lines]
    call  write_num
    say   sep
    mov   rdi, [rip + tot_words]
    call  write_num
    say   sep
    mov   rdi, [rip + tot_bytes]
    call  write_num
    say   sep
    say   total_word
.L_start_status:
    xor   edi, edi
    test  r14, r14
    setnz dil
    jmp   .L_start_exit
.L_start_usage:
    lea   rdi, [rip + usage_msg]
    call  write_err_z
    mov   edi, 2
.L_start_exit:
    mov   eax, 60
    syscall
