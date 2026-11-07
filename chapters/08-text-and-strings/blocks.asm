# blocks.asm - the string instructions: rep stosb (fill), rep movsb (copy), repne scasb (search),
# repe cmpsb (compare), and the direction flag.
# Build: make    Run: ./blocks
.intel_syntax noprefix

.globl _start

.data
msg:    .asciz "Hello, world"       # zero-terminated: 12 characters and a 0
msg2:   .asciz "Hello, World"       # differs from msg in one letter
.equ msg_len, 12
same_msg: .ascii "same\n"
diff_msg: .ascii "different\n"

.bss
buf:    .skip 64

.macro print bufname, count         # write(1, bufname, count)
    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset \bufname
    mov   edx, \count
    syscall
.endm

.text
_start:
    cld                             # direction flag = 0: the instructions below move FORWARD

    # 1. rep stosb: store al at [rdi], rdi += 1, repeat rcx times. A fill.
    lea   rdi, [rip + buf]
    mov   al, '-'
    mov   ecx, 16
    rep stosb                       # 16 dashes; rdi now points just past them
    mov   al, 10
    stosb                           # one more store, no rep: the newline
    print buf, 17

    # 2. rep movsb: copy [rsi] to [rdi], both advance, repeat rcx times. A block copy.
    lea   rsi, [rip + msg]
    lea   rdi, [rip + buf]
    mov   ecx, msg_len
    rep movsb
    mov   al, 10
    stosb
    print buf, 13

    # 3. repne scasb: compare al with [rdi], rdi += 1, repeat while NOT equal. A search.
    #    Searching for the zero byte measures a string: rcx starts at -1 and counts down.
    lea   rdi, [rip + msg]
    xor   eax, eax                  # al = 0, the byte we look for
    mov   rcx, -1                   # "no limit"
    repne scasb                     # stops after comparing the 0: rdi is one past it
    not   rcx                       # rcx counted down from -1 once per byte examined (13 bytes, the 0 included):
                                    # -1 - 13 = -14, and `not` turns that into 13
    dec   rcx                       # drop the 0 itself: rcx = 12, the length
    mov   rdx, rcx                  # keep the length
    lea   rdi, [rip + buf]
    mov   al, '#'
    mov   rcx, rdx
    rep stosb                       # draw one '#' per character
    mov   al, 10
    stosb
    print buf, 13

    # 4. the same search for a particular byte: where is the 'w'?
    lea   rdi, [rip + msg]
    mov   al, 'w'
    mov   ecx, msg_len
    repne scasb                     # stops with rdi one past the 'w'
    lea   rdx, [rip + msg]
    neg   rdx
    lea   rdx, [rdx + rdi - 1]      # rdx = (rdi - 1) - msg = the index of the 'w' = 7
    lea   rdi, [rip + buf]
    mov   al, ' '
    mov   rcx, rdx
    rep stosb                       # that many spaces
    mov   al, '^'
    stosb
    mov   al, 10
    stosb
    print buf, 9                    # 7 spaces, '^', newline

    # 5. repe cmpsb: compare [rsi] with [rdi], repeat while EQUAL. ZF tells how it ended.
    lea   rsi, [rip + msg]
    lea   rdi, [rip + msg]
    mov   ecx, msg_len
    repe cmpsb                      # identical strings: all 12 equal, ZF = 1 at the end
    jne   .L_start_diff1
    print same_msg, 5
    jmp   .L_start_second
.L_start_diff1:
    print diff_msg, 10
.L_start_second:
    lea   rsi, [rip + msg]
    lea   rdi, [rip + msg2]
    mov   ecx, msg_len
    repe cmpsb                      # 'w' against 'W': the loop stops, ZF = 0
    jne   .L_start_diff2
    print same_msg, 5
    jmp   .L_start_overlap
.L_start_diff2:
    print diff_msg, 10

    # 6. the direction flag: copying overlapping blocks. Move "abcd" two places to the right
    #    inside "abcdef". Going forward would overwrite bytes before they are read; going
    #    BACKWARD (std) starts at the far end and is safe.
.L_start_overlap:
    lea   rdi, [rip + buf]
    mov   dword ptr [rdi], 0x64636261   # "abcd"
    mov   word ptr [rdi + 4], 0x6665    # "ef"
    mov   byte ptr [rdi + 6], 10
    std                             # direction flag = 1: rsi and rdi move DOWN
    lea   rsi, [rdi + 3]            # last byte of the source "abcd"
    lea   rdi, [rdi + 5]            # last byte of the destination (two places on)
    mov   ecx, 4
    rep movsb
    cld                             # always put the flag back
    print buf, 7                    # "ababcd"

    mov   eax, 60
    xor   edi, edi
    syscall
