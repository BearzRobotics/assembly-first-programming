// Zig calling an assembly function: `extern fn` is Zig's version of NASM's `extern`.
extern fn asm_double(x: i32) i32;

export fn zig_quad(x: i32) i32 {
    return asm_double(asm_double(x));
}
