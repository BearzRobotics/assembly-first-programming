// Chapter 18 in Rust: BinaryHeap (a MAX-heap; Reverse makes it a min-heap) and BTreeMap (a B-tree, not a binary tree).
use std::cmp::Reverse;
use std::collections::{BTreeMap, BinaryHeap};
use std::time::Instant;

fn main() {
    // the same nine numbers as the chapter, as (priority, payload) pairs, popped smallest first
    let vals = [9u32, 4, 7, 1, 8, 2, 6, 3, 5];
    let mut heap: BinaryHeap<Reverse<(u32, u32)>> = vals.iter().enumerate().map(|(i, &v)| Reverse((v, i as u32))).collect();
    // (collect() on an iterator of a BinaryHeap builds it with one heapify: O(n), like pq_load)
    let mut out = Vec::new();
    while let Some(Reverse((p, _))) = heap.pop() {
        out.push(p);
    }
    println!("Rust BinaryHeap<Reverse<(u32, u32)>> pops {:?}", out);
    let mut max = BinaryHeap::from(vec![9, 4, 7, 1, 8, 2, 6, 3, 5]);
    println!("Rust BinaryHeap (a max-heap by default) pops {:?} first", max.pop().unwrap());

    // the tree that cannot degenerate: sorted keys are the worst case for a plain binary search tree
    let n = 1_000_000u32;
    let t0 = Instant::now();
    let mut map = BTreeMap::new();
    for k in 0..n {
        map.insert(k, k * 2);
    }
    let ms = t0.elapsed().as_secs_f64() * 1000.0;
    let first = map.iter().next().unwrap();
    let last = map.iter().next_back().unwrap();
    println!("Rust BTreeMap: {} sorted keys inserted, first {:?}, last {:?} (a plain binary search tree would need {} comparisons)", map.len(), first, last, (n as u64) * (n as u64 - 1) / 2);
    eprintln!("Rust BTreeMap: that took {ms:.0} ms (one run)");
    let ordered: Vec<u32> = map.range(10..15).map(|(k, _)| *k).collect();
    println!("Rust BTreeMap: range(10..15) walks {:?} in order", ordered);
}
