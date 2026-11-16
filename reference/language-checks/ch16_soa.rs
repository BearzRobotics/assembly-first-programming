// Chapter 16: array of structures (Vec<Character>) against a structure of arrays (separate Vecs), in Rust.
use std::hint::black_box;
use std::time::Instant;
const N: u32 = 1_000_000;
const R: u32 = 50;
#[repr(C)]
#[derive(Clone, Copy)]
struct Character { xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [u8; 32], class_id: u8, level: u8, scores: [u8; 6] }
fn main() {
    let blank = Character { xp: 0, hp_max: 0, hp_cur: 0, name_len: 0, name: [0; 32], class_id: 0, level: 0, scores: [0; 6] };
    let mut aos = vec![blank; N as usize];
    let mut xp = vec![0u32; N as usize];
    for i in 0..N as usize { aos[i].xp = (i as u32) & 1023; xp[i] = (i as u32) & 1023; }
    println!("Rust: size_of::<Character>() = {}", std::mem::size_of::<Character>());
    let t = Instant::now();
    let mut sum = 0u32;
    for _ in 0..R { sum = black_box(&aos).iter().fold(0u32, |a, c| a.wrapping_add(c.xp)); }
    println!("Rust: Vec<Character>, total xp {sum}: {} ms", t.elapsed().as_millis());
    let t = Instant::now();
    for _ in 0..R { sum = black_box(&xp).iter().fold(0u32, |a, x| a.wrapping_add(*x)); }
    println!("Rust: separate Vec<u32>, total xp {sum}: {} ms", t.elapsed().as_millis());
    let mut party = vec![100u32, 250, 7];
    party.swap_remove(0);
    println!("Rust: Vec::swap_remove(0) on [100, 250, 7] leaves {party:?}: the last element moved into the hole");
}
