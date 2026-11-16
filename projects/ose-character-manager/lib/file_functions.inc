# file_functions.inc - Chapter 17: working with files through system calls.
#
# A FILE DESCRIPTOR is a small number the kernel gives you when you open a file; read, write, and close take it.
# 0, 1, and 2 are already open when the program starts (standard input, output, and error).
#
# Every function here reports failure the way the kernel does: a NEGATIVE number in rax, the negated error number
# (-2 is ENOENT, "no such file or directory"; Appendix D section D.4). Callers must check.
#
# The two facts this file is built around:
#   * read and write may transfer FEWER bytes than you asked for. A correct program loops until it has everything.
#   * a program can die half way through writing a file. file_save never lets that damage the old file: it writes a
#     NEW file next to it and renames it over the old one in one step.
#
# System V AMD64 calling convention (Chapter 9): arguments in rdi, rsi, rdx, rcx; rbx, rbp, r12-r15 preserved.

.equ O_RDONLY, 0
.equ O_WRONLY, 1
.equ O_CREAT, 0100                  # octal 100 = 64
.equ O_TRUNC, 01000                 # octal 1000 = 512
.equ O_EXCL, 0200
.equ O_APPEND, 02000
.equ SEEK_SET, 0
.equ SEEK_END, 2
.equ EINTR, 4
.equ FILE_MAX, 1048576              # file_load refuses files larger than 1 MiB

.text

# file_open(rdi = path (zero-terminated), esi = flags, edx = mode if the file may be created) -> rax = fd, or -errno
file_open:
    mov   eax, 2                    # open(path, flags, mode)
    syscall
    ret

# file_close(edi = fd) -> rax = 0, or -errno
file_close:
    mov   eax, 3
    syscall
    ret

# write_all(edi = fd, rsi = bytes, rdx = count) -> rax = 0 if EVERY byte was written, else -errno
# write may write fewer bytes than asked; this keeps going from where it stopped.
write_all:
    push  rbx
    push  r12
    push  r13
    mov   ebx, edi
    mov   r12, rsi
    mov   r13, rdx
.Lwrite_all_again:
    test  r13, r13
    jz    .Lwrite_all_done
    mov   eax, 1                    # write(fd, p, left)
    mov   edi, ebx
    mov   rsi, r12
    mov   rdx, r13
    syscall
    cmp   rax, -EINTR               # interrupted by a signal before writing anything: just try again
    je    .Lwrite_all_again
    test  rax, rax
    js    .Lwrite_all_out           # any other negative result is an error: pass it on
    jz    .Lwrite_all_zero          # 0 bytes written for a non-zero request should not happen: do not loop forever
    add   r12, rax                  # advance past what was written ...
    sub   r13, rax                  # ... and ask for only what is left
    jmp   .Lwrite_all_again
.Lwrite_all_zero:
    mov   rax, -5                   # -EIO
    jmp   .Lwrite_all_out
.Lwrite_all_done:
    xor   eax, eax
.Lwrite_all_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# read_all(edi = fd, rsi = buffer, rdx = capacity) -> rax = number of bytes read (0 for an empty file), or -errno
# Keeps reading until end of file (read returns 0) or the buffer is full. read may return fewer bytes than asked
# even when more are coming (pipes and terminals do this all the time), so one read is never enough.
read_all:
    push  rbx
    push  r12
    push  r13
    push  r14
    mov   ebx, edi
    mov   r12, rsi
    mov   r13, rdx
    xor   r14d, r14d                # r14 = total so far
.Lread_all_again:
    cmp   r14, r13
    jae   .Lread_all_done           # buffer full
    xor   eax, eax                  # read(fd, buffer + total, capacity - total)
    mov   edi, ebx
    lea   rsi, [r12 + r14]
    mov   rdx, r13
    sub   rdx, r14
    syscall
    cmp   rax, -EINTR
    je    .Lread_all_again
    test  rax, rax
    js    .Lread_all_out            # error
    jz    .Lread_all_done           # end of file
    add   r14, rax
    jmp   .Lread_all_again
.Lread_all_done:
    mov   rax, r14
.Lread_all_out:
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# file_load(rdi = path) -> rax = address of the file's contents, in heap memory, followed by a zero byte;
#                          rdx = its length.  On failure: rax = 0 and rdx = -errno.
# The caller owns the block and must mem_free it (Chapter 14). Files over FILE_MAX bytes are refused (-EFBIG = -27).
file_load:
    push  rbx
    push  r12
    push  r13
    xor   esi, esi                  # O_RDONLY
    xor   edx, edx
    call  file_open
    test  rax, rax
    js    .Lfile_load_fail_open
    mov   ebx, eax                  # ebx = fd
    mov   edi, ebx                  # size = lseek(fd, 0, SEEK_END)
    xor   esi, esi
    mov   edx, SEEK_END
    mov   eax, 8
    syscall
    test  rax, rax
    js    .Lfile_load_fail_close    # not seekable (a pipe, for example): rax is -ESPIPE
    mov   r12, rax                  # r12 = size
    cmp   r12, FILE_MAX
    ja    .Lfile_load_toobig
    mov   edi, ebx                  # back to the start: lseek(fd, 0, SEEK_SET)
    xor   esi, esi
    xor   edx, edx
    mov   eax, 8
    syscall
    lea   rdi, [r12 + 1]            # one extra byte for the zero that ends the text
    call  mem_alloc
    test  rax, rax
    jz    .Lfile_load_nomem
    mov   r13, rax                  # r13 = the buffer
    mov   edi, ebx
    mov   rsi, r13
    mov   rdx, r12
    call  read_all
    test  rax, rax
    js    .Lfile_load_fail_read
    mov   r12, rax                  # the number of bytes really read (the file may have changed size)
    mov   byte ptr [r13 + r12], 0
    mov   edi, ebx
    call  file_close
    mov   rax, r13
    mov   rdx, r12
    jmp   .Lfile_load_out
.Lfile_load_fail_read:
    mov   r12, rax
    mov   rdi, r13
    call  mem_free
    mov   rax, r12
    jmp   .Lfile_load_fail_close
.Lfile_load_toobig:
    mov   rax, -27                  # -EFBIG
    jmp   .Lfile_load_fail_close
.Lfile_load_nomem:
    mov   rax, -12                  # -ENOMEM
.Lfile_load_fail_close:
    mov   r12, rax                  # keep the error across the close
    mov   edi, ebx
    call  file_close
    mov   rax, r12
.Lfile_load_fail_open:
    mov   rdx, rax                  # rdx = -errno
    xor   eax, eax                  # rax = 0
.Lfile_load_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# file_save(rdi = path, rsi = bytes, rdx = count) -> rax = 0 on success, or -errno
# The "write a new file, then rename" recipe:
#   1. write the bytes to  path.tmp  (created, or emptied if it is left over from a crash)
#   2. fsync it: make the kernel put the data on the disk, not just in its cache
#   3. close it, then rename(path.tmp, path): one step that replaces the old file with the new one
# If anything fails (or the power goes out) before step 3, the old file is untouched. A reader sees the old file or
# the complete new file, never half of each.
file_save:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    sub   rsp, 520                  # a 512-byte buffer for the temporary name, at [rsp]; keeps rsp 16-aligned
    mov   r12, rdi                  # r12 = path
    mov   r13, rsi                  # r13 = bytes
    mov   r14, rdx                  # r14 = count
    call  strlen                    # (rdi is still the path)
    cmp   rax, 500
    ja    .Lfile_save_toolong
    mov   rcx, rax
    mov   rsi, r12                  # copy path, then ".tmp", then a zero byte
    lea   rdi, [rsp]
    rep movsb
    mov   dword ptr [rdi], 0x706D742E   # ".tmp" (little-endian: '.', 't', 'm', 'p')
    mov   byte ptr [rdi + 4], 0
    lea   rdi, [rsp]
    mov   esi, O_WRONLY | O_CREAT | O_TRUNC
    mov   edx, 0644                 # owner may read and write; everyone else may read
    call  file_open
    test  rax, rax
    js    .Lfile_save_out
    mov   ebx, eax                  # ebx = fd of the temporary file
    mov   edi, ebx
    mov   rsi, r13
    mov   rdx, r14
    call  write_all
    test  rax, rax
    js    .Lfile_save_fail_close
    mov   eax, 74                   # fsync(fd)
    mov   edi, ebx
    syscall
    test  rax, rax
    js    .Lfile_save_fail_close
    mov   edi, ebx
    call  file_close
    test  rax, rax
    js    .Lfile_save_fail_unlink
    mov   eax, 82                   # rename(path.tmp, path)
    lea   rdi, [rsp]
    mov   rsi, r12
    syscall
    test  rax, rax
    jns   .Lfile_save_out
    jmp   .Lfile_save_fail_unlink
.Lfile_save_toolong:
    mov   rax, -36                  # -ENAMETOOLONG
    jmp   .Lfile_save_out
.Lfile_save_fail_close:
    mov   r13, rax                  # keep the error
    mov   edi, ebx
    call  file_close
    mov   rax, r13
.Lfile_save_fail_unlink:
    mov   r13, rax                  # remove the half-written temporary file; keep the error
    mov   eax, 87                   # unlink(path.tmp)
    lea   rdi, [rsp]
    syscall
    mov   rax, r13
.Lfile_save_out:
    add   rsp, 520
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# errno_name(edi = a positive error number) -> rax = a zero-terminated message such as "No such file or directory"
# A table of pairs (number, message address) searched from the top (Chapter 13); the last entry catches the rest.
.data
errno_table:
    .quad 2, em_noent
    .quad 5, em_io
    .quad 12, em_nomem
    .quad 13, em_acces
    .quad 17, em_exist
    .quad 20, em_notdir
    .quad 21, em_isdir
    .quad 27, em_fbig
    .quad 28, em_nospc
    .quad 30, em_rofs
    .quad 36, em_nametoolong
    .quad 0, em_other
em_noent: .asciz "No such file or directory"
em_io: .asciz "Input/output error"
em_nomem: .asciz "Out of memory"
em_acces: .asciz "Permission denied"
em_exist: .asciz "File exists"
em_notdir: .asciz "Not a directory"
em_isdir: .asciz "Is a directory"
em_fbig: .asciz "File too large"
em_nospc: .asciz "No space left on device"
em_rofs: .asciz "Read-only file system"
em_nametoolong: .asciz "File name too long"
em_other: .asciz "Unexpected error"
.text
errno_name:
    lea   rcx, [rip + errno_table]
.Lerrno_name_next:
    mov   rax, [rcx]
    test  rax, rax
    jz    .Lerrno_name_found        # the 0 entry: the catch-all
    cmp   rax, rdi
    je    .Lerrno_name_found
    add   rcx, 16
    jmp   .Lerrno_name_next
.Lerrno_name_found:
    mov   rax, [rcx + 8]
    ret

# write_err_z(rdi = zero-terminated string): write it to standard ERROR (file descriptor 2). Error messages go there so
# that `./prog > out.txt` does not hide them in the file (Chapter 2, "Streams and redirection").
write_err_z:
    push  rdi
    call  strlen                    # (strlen is in io_functions.inc)
    pop   rsi
    mov   rdx, rax
    mov   edi, 2
    mov   eax, 1
    syscall
    ret

# write_err_num(edi = unsigned number): write its decimal digits to standard ERROR (like write_num, but descriptor 2)
write_err_num:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 16
    lea   rsi, [rsp + 16]
    mov   eax, edi
    mov   ecx, 10
.Lwrite_err_num_digit:
    xor   edx, edx
    div   ecx
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .Lwrite_err_num_digit
    lea   rdx, [rsp + 16]
    sub   rdx, rsi                  # length
    mov   edi, 2
    mov   eax, 1
    syscall
    leave
    ret
