// Chapter 31: the same record in Rust. Without #[repr(C)] the compiler may reorder the fields; with it the layout is C's.
use std::mem::{offset_of, size_of};
#[repr(C)]
struct Character { xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [u8; 32], class_id: u8, level: u8, scores: [u8; 6] }
struct Free { xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [u8; 32], class_id: u8, level: u8, scores: [u8; 6] }
fn main() {
    println!("Rust size {}: xp {} hp_max {} hp_cur {} name_len {} name {} class_id {} level {} scores {}", size_of::<Character>(),
        offset_of!(Character, xp), offset_of!(Character, hp_max), offset_of!(Character, hp_cur), offset_of!(Character, name_len),
        offset_of!(Character, name), offset_of!(Character, class_id), offset_of!(Character, level), offset_of!(Character, scores));
    println!("Rust without repr(C): size {} (the same size here, but the compiler is free to reorder the fields: nothing promises it)", size_of::<Free>());
}
