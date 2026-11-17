# countfile.asm - count the bytes and lines of a file, reading it in SMALL pieces on purpose.
# Build: make    Run: ./countfile FILE        Watch the system calls:  strace -e trace=read ./countfile FILE
#
# read(fd, buffer, count) may return FEWER bytes than count (and 0 at the end of the file), so the program keeps
# reading until it gets 0. The buffer is only 16 bytes here so that even a short file needs several reads and the
# loop is exercised. (Change BUFSZ to 4096 and compare the strace output.)
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "file.inc"

.equ BUFSZ, 16

.data
defstr usage_msg, "usage: countfile FILE\n"
defstr m_bytes, " bytes, "
defstr m_lines, " lines\n"
e_open: .asciz "countfile: cannot open "
e_read: .asciz "countfile: cannot read "
e_colon: .asciz ": "
e_nl: .asciz "\n"

.bss
buf: .skip BUFSZ

.text
_start:
    cmp   qword ptr [rsp], 2        # argc: the program's name and one argument
    jne   .L_start_usage
    mov   r12, [rsp + 16]           # r12 = argv[1], the file name

    mov   rdi, r12
    mov   esi, O_RDONLY
    xor   edx, edx
    call  file_open
    test  rax, rax
    js    .L_start_open_failed
    mov   ebx, eax                  # ebx = the file descriptor
    xor   r13d, r13d                # r13 = bytes so far
    xor   r14d, r14d                # r14 = lines so far
.L_start_read:
    xor   eax, eax                  # read(fd, buf, BUFSZ)
    mov   edi, ebx
    lea   rsi, [rip + buf]
    mov   edx, BUFSZ
    syscall
    test  rax, rax
    js    .L_start_read_failed
    jz    .L_start_eof              # 0 bytes: the end of the file
    add   r13, rax                  # rax may be anything from 1 to BUFSZ
    xor   ecx, ecx
.L_start_scan:                      # count the newline bytes (10) among the rax bytes just read
    cmp   byte ptr [buf + rcx], 10
    jne   .L_start_not_nl
    inc   r14
.L_start_not_nl:
    inc   rcx
    cmp   rcx, rax
    jb    .L_start_scan
    jmp   .L_start_read
.L_start_eof:
    mov   edi, ebx
    call  file_close
    mov   rdi, r13
    call  write_num
    say   m_bytes
    mov   rdi, r14
    call  write_num
    say   m_lines
    xor   edi, edi                  # exit status 0
    jmp   .L_start_exit

.L_start_open_failed:
    lea   rdi, [rip + e_open]
    jmp   .L_start_report
.L_start_read_failed:
    lea   rdi, [rip + e_read]
.L_start_report:                    # rax = -errno, rdi = the start of the message
    mov   r13, rax
    call  write_err_z
    mov   rdi, r12
    call  write_err_z
    lea   rdi, [rip + e_colon]
    call  write_err_z
    mov   rdi, r13
    neg   rdi
    call  errno_name
    mov   rdi, rax
    call  write_err_z
    lea   rdi, [rip + e_nl]
    call  write_err_z
    mov   edi, 1                    # exit status 1: failure
    jmp   .L_start_exit
.L_start_usage:
    mov   eax, 1
    mov   edi, 2
    mov   rsi, offset usage_msg
    mov   edx, offset usage_msg_len
    syscall
    mov   edi, 2
.L_start_exit:
    mov   eax, 60
    syscall
