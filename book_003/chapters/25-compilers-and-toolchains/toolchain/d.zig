// a 128-bit division: x86-64 has no instruction for it, so the compiler calls a helper from compiler-rt
export fn div128(a: u128, b: u128) u128 {
    return a / b;
}
