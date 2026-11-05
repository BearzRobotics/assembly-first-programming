use std::mem::{size_of, align_of, offset_of};
struct Careless { a: u8, b: u32, c: u8, d: u32 }                       // Rust's default layout
#[repr(C)] struct CarelessC { a: u8, b: u32, c: u8, d: u32 }           // C layout
#[repr(C)] struct Character {
    xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [u8; 32], class_id: u8, level: u8, scores: [u8; 6],
}
fn main() {
    println!("Rust default  Careless : size {}, align {}", size_of::<Careless>(), align_of::<Careless>());
    println!("Rust repr(C)  Careless : size {}, offsets a={} b={} c={} d={}", size_of::<CarelessC>(),
        offset_of!(CarelessC, a), offset_of!(CarelessC, b), offset_of!(CarelessC, c), offset_of!(CarelessC, d));
    println!("Rust repr(C)  Character: size {}, offsets xp={} hp_max={} hp_cur={} name_len={} name={} class_id={} level={} scores={}",
        size_of::<Character>(), offset_of!(Character, xp), offset_of!(Character, hp_max), offset_of!(Character, hp_cur),
        offset_of!(Character, name_len), offset_of!(Character, name), offset_of!(Character, class_id), offset_of!(Character, level), offset_of!(Character, scores));
}
