# main.asm - The assembly program calls one function from each of three other languages. Each takes (a, b) and returns a + b.
.intel_syntax noprefix

.globl _start
.extern c_add
.extern rust_add
.extern zig_add
.text
_start:
    mov   edi, 20
    mov   esi, 22
    call  c_add             # 42, from C
    mov   ebx, eax          # keep it (ebx is preserved across calls)
    mov   edi, 20
    mov   esi, 22
    call  rust_add          # 42, from Rust
    add   ebx, eax
    mov   edi, 20
    mov   esi, 22
    call  zig_add           # 42, from Zig
    add   ebx, eax          # 126 = 3 x 42
    mov   edi, ebx
    mov   eax, 60
    syscall
