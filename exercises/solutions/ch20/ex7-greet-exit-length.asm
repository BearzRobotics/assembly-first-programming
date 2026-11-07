# ex7: greet.asm with one change: the exit code is the length of the name.
# (original) greet.asm: a Windows console program. Read a name from standard input, write "Hello, <name>!".
# It uses no C library at all: only functions that kernel32.dll exports (Win32), called through the import table.
# Build (see the Makefile):  llvm-mc -triple=x86_64-pc-windows-msvc ...  then  lld-link ...
.intel_syntax noprefix

.set STD_INPUT_HANDLE,  -10         # GetStdHandle takes these odd-looking constants (documented in processenv.h)
.set STD_OUTPUT_HANDLE, -11
.set BUFSIZE, 64

# Frame layout (offsets from rsp after the sub). The Microsoft x64 ABI makes the CALLER reserve 32 bytes of
# "shadow space" above the return address for the callee's four register arguments; a fifth argument goes just above.
.set ARG5,       32                 # [rsp+32]  fifth argument of ReadFile/WriteFile (lpOverlapped)
.set BYTES_DONE, 40                 # [rsp+40]  DWORD that ReadFile/WriteFile fills in
.set BUFFER,     48                 # [rsp+48 .. rsp+111]  the line
.set FRAME,      136                # 8 (return address) + 136 = 144 = 9 * 16: rsp is 16-byte aligned at every call

.section .rdata,"dr"
hello:  .ascii "Hello, "
.set hello_len, . - hello
bang:   .ascii "!\r\n"
.set bang_len, . - bang
ask:    .ascii "Name: "
.set ask_len, . - ask

.text
.globl start                        # the entry point (lld-link /entry:start); there is no C runtime and no main
start:
    sub   rsp, FRAME

    mov   ecx, STD_INPUT_HANDLE
    call  [rip + __imp_GetStdHandle]    # HANDLE GetStdHandle(DWORD)   rcx = which; result in rax
    mov   rsi, rax                      # rsi = input handle   (rbx, rsi, rdi, r12-r15 survive calls on Windows)
    mov   ecx, STD_OUTPUT_HANDLE
    call  [rip + __imp_GetStdHandle]
    mov   rdi, rax                      # rdi = output handle

    mov   rcx, rdi                      # BOOL WriteFile(HANDLE, LPCVOID buf, DWORD len, LPDWORD written, LPOVERLAPPED)
    lea   rdx, [rip + ask]              #   rcx, rdx, r8, r9, then the stack: NOT rdi, rsi, rdx, r10 as for a Linux syscall
    mov   r8d, offset ask_len
    lea   r9, [rsp + BYTES_DONE]
    mov   qword ptr [rsp + ARG5], 0
    call  [rip + __imp_WriteFile]

    mov   rcx, rsi                      # BOOL ReadFile(HANDLE, LPVOID buf, DWORD max, LPDWORD read, LPOVERLAPPED)
    lea   rdx, [rsp + BUFFER]
    mov   r8d, BUFSIZE
    lea   r9, [rsp + BYTES_DONE]
    mov   qword ptr [rsp + ARG5], 0
    call  [rip + __imp_ReadFile]

    mov   ebx, [rsp + BYTES_DONE]       # ebx = how many bytes arrived (rbx is also preserved across calls)
.Lstart_trim:                           # drop the line ending: "\r\n" from a console, "\n" from a pipe
    test  ebx, ebx
    jz    .Lstart_trimmed
    movzx eax, byte ptr [rsp + BUFFER + rbx - 1]
    cmp   eax, 10
    je    .Lstart_drop
    cmp   eax, 13
    jne   .Lstart_trimmed
.Lstart_drop:
    dec   ebx
    jmp   .Lstart_trim
.Lstart_trimmed:

    mov   rcx, rdi                      # "Hello, "
    lea   rdx, [rip + hello]
    mov   r8d, offset hello_len
    lea   r9, [rsp + BYTES_DONE]
    mov   qword ptr [rsp + ARG5], 0
    call  [rip + __imp_WriteFile]

    mov   rcx, rdi                      # the name
    lea   rdx, [rsp + BUFFER]
    mov   r8d, ebx
    lea   r9, [rsp + BYTES_DONE]
    mov   qword ptr [rsp + ARG5], 0
    call  [rip + __imp_WriteFile]

    mov   rcx, rdi                      # "!\r\n"
    lea   rdx, [rip + bang]
    mov   r8d, offset bang_len
    lea   r9, [rsp + BYTES_DONE]
    mov   qword ptr [rsp + ARG5], 0
    call  [rip + __imp_WriteFile]

    mov   ecx, ebx                      # exit code = the number of characters in the name (ebx, set above)
    call  [rip + __imp_ExitProcess]
