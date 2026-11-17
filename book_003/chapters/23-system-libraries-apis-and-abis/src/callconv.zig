//! Four functions whose only job is to show how the C calling convention moves values (section 23.2).
pub const Pair = extern struct { a: u64, b: u64 }; // 16 bytes: returned in rax:rdx
pub const Big = extern struct { a: u64, b: u64, c: u64 }; // 24 bytes: returned through a hidden pointer

export fn make_pair(a: u64, b: u64) callconv(.c) Pair {
    return .{ .a = a +% 1, .b = b +% 2 };
}

export fn make_big(a: u64) callconv(.c) Big {
    return .{ .a = a, .b = a +% 1, .c = a +% 2 };
}

export fn sum_f(a: f64, b: f64) callconv(.c) f64 {
    return a + b;
}

/// the seventh integer argument does not fit in registers: it is read from the stack
export fn seventh(a: u64, b: u64, c: u64, d: u64, e: u64, f: u64, g: u64) callconv(.c) u64 {
    return a + b + c + d + e + f + g;
}
