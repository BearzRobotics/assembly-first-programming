// Chapter 15: Rust's Vec (array, and stack), VecDeque (ring buffer), LinkedList. Front insertion, timed.
use std::collections::{LinkedList, VecDeque};
use std::time::Instant;
fn main() {
    let n = 20_000u32;
    let t = Instant::now();
    let mut v: Vec<u32> = Vec::new();
    for i in 0..n { v.insert(0, i); }
    let a = t.elapsed();
    let t = Instant::now();
    let mut d: VecDeque<u32> = VecDeque::new();
    for i in 0..n { d.push_front(i); }
    let b = t.elapsed();
    let t = Instant::now();
    let mut l: LinkedList<u32> = LinkedList::new();
    for i in 0..n { l.push_front(i); }
    let c = t.elapsed();
    println!("Rust, {} inserts at the front: Vec::insert(0) {:?} (len {}), VecDeque::push_front {:?} (len {}), LinkedList::push_front {:?} (len {})",
             n, a, v.len(), b, d.len(), c, l.len());
    // a queue: VecDeque wraps around inside one buffer
    let mut q: VecDeque<u32> = VecDeque::with_capacity(8);
    for i in 1..=8 { q.push_back(i); }
    q.pop_front(); q.pop_front(); q.push_back(9);
    println!("Rust VecDeque after 8 pushes, 2 pops, 1 push: {:?}  (as two slices: {:?})", q, q.as_slices());
}
