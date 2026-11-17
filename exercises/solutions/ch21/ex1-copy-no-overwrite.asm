# Exercise 1: copyfile.asm that refuses to overwrite an existing destination (O_EXCL). Original header follows.
# copyfile.asm - copy a file: copyfile SOURCE DESTINATION
# Build: make    Run: ./copyfile a.txt b.txt        Watch the system calls:  strace ./copyfile a.txt b.txt
#
# open the source for reading; open (and create, or empty) the destination for writing;
# then repeat: read a piece, write EXACTLY the piece that was read; stop when read returns 0; close both.
# The number of bytes to write is the number read returned, NOT the size of the buffer: a short last piece
# must not be padded out with whatever was left in the buffer (debugging/broken/21-copy-too-much).
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "file.inc"

.equ BUFSZ, 4096

.data
usage_msg: .asciz "usage: copyfile SOURCE DESTINATION\n"
e_prog: .asciz "copyfile: "
e_open_src: .asciz "cannot open "
e_open_dst: .asciz "cannot create "
e_read: .asciz "cannot read "
e_write: .asciz "cannot write "
e_colon: .asciz ": "
e_nl: .asciz "\n"

.bss
buf: .skip BUFSZ

.text
_start:
    cmp   qword ptr [rsp], 3        # argc: the program's name and two arguments
    jne   .L_start_usage
    mov   r12, [rsp + 16]           # r12 = argv[1], the source
    mov   r13, [rsp + 24]           # r13 = argv[2], the destination

    mov   rdi, r12
    mov   esi, O_RDONLY
    xor   edx, edx
    call  file_open
    test  rax, rax
    js    .L_start_src_failed
    mov   ebx, eax                  # ebx = source descriptor

    mov   rdi, r13
    mov   esi, O_WRONLY | O_CREAT | O_EXCL     # O_EXCL: fail with EEXIST if the file is already there
    mov   edx, 0644
    call  file_open
    test  rax, rax
    js    .L_start_dst_failed
    mov   r14d, eax                 # r14 = destination descriptor

.L_start_loop:
    xor   eax, eax                  # read(source, buf, BUFSZ)
    mov   edi, ebx
    lea   rsi, [rip + buf]
    mov   edx, BUFSZ
    syscall
    test  rax, rax
    js    .L_start_read_failed
    jz    .L_start_done             # end of the source
    mov   rdx, rax                  # write EXACTLY as many bytes as were read
    mov   edi, r14d
    lea   rsi, [rip + buf]
    call  write_all
    test  rax, rax
    js    .L_start_write_failed
    jmp   .L_start_loop

.L_start_done:
    mov   edi, r14d                 # close the destination first, and CHECK it: on some file systems a write
    call  file_close                # error is only reported when the file is closed
    test  rax, rax
    js    .L_start_write_failed
    mov   edi, ebx
    call  file_close
    xor   edi, edi
    jmp   .L_start_exit

.L_start_src_failed:
    lea   rdi, [rip + e_open_src]
    mov   r15, r12
    jmp   .L_start_report
.L_start_dst_failed:
    lea   rdi, [rip + e_open_dst]
    mov   r15, r13
    jmp   .L_start_report
.L_start_read_failed:
    lea   rdi, [rip + e_read]
    mov   r15, r12
    jmp   .L_start_report
.L_start_write_failed:
    lea   rdi, [rip + e_write]
    mov   r15, r13
.L_start_report:                    # rax = -errno, rdi = what failed, r15 = the file name
    mov   r12, rax
    push  rdi
    lea   rdi, [rip + e_prog]
    call  write_err_z
    pop   rdi
    call  write_err_z
    mov   rdi, r15
    call  write_err_z
    lea   rdi, [rip + e_colon]
    call  write_err_z
    mov   rdi, r12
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
