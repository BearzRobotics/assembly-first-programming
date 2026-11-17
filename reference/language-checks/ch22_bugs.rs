// Chapter 22: Rust turns the same bugs into panics with a message, a location, and (on request) a backtrace.
fn main() {
    let which: u32 = std::env::args().nth(1).and_then(|a| a.parse().ok()).unwrap_or(0);
    let table = [10u32, 20, 30];
    let i = std::hint::black_box(3usize);
    match which {
        0 => { let _ = table[i]; }                                       // index out of bounds
        1 => { let big = std::hint::black_box(u32::MAX); let _ = big + 1; }   // overflow: checked in a debug build
        _ => { debug_assert!(which == 0, "an invariant that does not hold"); }
    }
}
