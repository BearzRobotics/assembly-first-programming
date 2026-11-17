// Chapter 31: the same structures as Rust's standard library gives them.
use std::collections::{BTreeMap, BinaryHeap, HashMap};
use std::cmp::Reverse;
fn main() {
    let mut v: Vec<u32> = Vec::new();                                  // Chapter 15: the dynamic array
    for x in [30, 10, 20] { v.push(x); }
    println!("Rust Vec: len {}, last {}", v.len(), v[v.len() - 1]);
    let mut xp = vec![100u32, 250];                                    // Chapter 16: swap_remove (a Vec of structs is an array of structures:
    xp.swap_remove(0);                                                 //   a structure of arrays is separate Vecs, or a crate)
    println!("Rust Vec::swap_remove(0): {:?}", xp);
    let mut m: HashMap<&str, u32> = HashMap::new();                    // Chapter 17: hash map
    m.insert("isolde", 2);
    println!("Rust HashMap: isolde -> {}, missing -> {:?}", m["isolde"], m.get("pip"));
    let mut h = BinaryHeap::new();                                     // Chapter 18: a binary heap (a MAX heap; Reverse makes it a min heap)
    for x in [30u32, 10, 20] { h.push(Reverse(x)); }
    println!("Rust BinaryHeap<Reverse>: pops {} first", h.pop().unwrap().0);
    let mut t = BTreeMap::new();                                       // Chapter 18: a balanced search tree (a B-tree)
    for k in [30u32, 10, 20] { t.insert(k, ()); }
    println!("Rust BTreeMap: keys in order {:?}", t.keys().collect::<Vec<_>>());
    let mut xs = [30u32, 10, 20];                                      // Chapter 20: sorting and binary search
    xs.sort_unstable();
    println!("Rust sort_unstable: {:?}; binary_search(20) = {:?}", xs, xs.binary_search(&20));
    let mut words = [0u64; 2];                                         // Chapter 20: a bitset is a few lines of u64 words (no std type)
    words[65 / 64] |= 1 << (65 % 64);
    println!("Rust bitset by hand: bit 65 is {}, count {}", words[1] >> 1 & 1 == 1, words.iter().map(|w| w.count_ones()).sum::<u32>());
    // Chapter 19: there is no arena in std (the `bumpalo` crate is the usual one) and no pool: Vec<Option<T>> with a free list is the pattern.
}
