# main2.asm - The assembly program calls Zig and Rust functions, which call back into the assembly function asm_double.
.intel_syntax noprefix

.globl _start
.extern zig_quad
.extern rust_quad
.text
_start:
    mov   edi, 5
    call  zig_quad          # 5 -> 10 -> 20   (inside, Zig calls asm_double twice)
    mov   ebx, eax
    mov   edi, 5
    call  rust_quad         # 20 (Rust calls asm_double twice)
    add   ebx, eax          # 40
    mov   edi, ebx
    mov   eax, 60
    syscall
