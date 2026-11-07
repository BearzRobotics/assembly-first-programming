# Exercise 4: applog FILE TEXT - append TEXT and a newline to FILE (creating it if needed), without ever erasing it.
# Run it twice and the file has two lines. O_APPEND makes every write go to the END of the file, whatever else happened.
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ ex4-append-log.asm -o x.o && ld -o applog x.o
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "file.inc"

.data
usage_msg: .asciz "usage: applog FILE TEXT\n"
e_msg: .asciz "applog: cannot append to "
e_colon: .asciz ": "
e_nl: .asciz "\n"
nl_byte: .byte 10

.text
_start:
    cmp   qword ptr [rsp], 3
    jne   .L_start_usage
    mov   r12, [rsp + 16]           # FILE
    mov   r13, [rsp + 24]           # TEXT
    mov   rdi, r12
    mov   esi, O_WRONLY | O_CREAT | O_APPEND
    mov   edx, 0644
    call  file_open
    test  rax, rax
    js    .L_start_failed
    mov   ebx, eax
    mov   rdi, r13                  # how long is TEXT?
    call  strlen
    mov   edi, ebx                  # write TEXT ...
    mov   rsi, r13
    mov   rdx, rax
    call  write_all
    test  rax, rax
    js    .L_start_failed
    mov   edi, ebx                  # ... and the newline
    lea   rsi, [rip + nl_byte]
    mov   edx, 1
    call  write_all
    test  rax, rax
    js    .L_start_failed
    mov   edi, ebx
    call  file_close
    xor   edi, edi
    jmp   .L_start_exit
.L_start_failed:
    mov   r14, rax
    lea   rdi, [rip + e_msg]
    call  write_err_z
    mov   rdi, r12
    call  write_err_z
    lea   rdi, [rip + e_colon]
    call  write_err_z
    mov   rdi, r14
    neg   rdi
    call  errno_name
    mov   rdi, rax
    call  write_err_z
    lea   rdi, [rip + e_nl]
    call  write_err_z
    mov   edi, 1
    jmp   .L_start_exit
.L_start_usage:
    lea   rdi, [rip + usage_msg]
    call  write_err_z
    mov   edi, 2
.L_start_exit:
    mov   eax, 60
    syscall
