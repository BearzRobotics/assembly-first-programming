// Chapter 19: the same job as bench.asm in Rust, plus a generational pool in a few lines (this is what the `slotmap` crate does).
use std::time::Instant;

#[derive(Clone, Copy, PartialEq, Debug)]
struct Handle { idx: u32, generation: u32 }

struct Pool<T> { slots: Vec<(u32, Option<T>)>, free: Vec<u32> }      // a generation and a maybe-value per slot; a stack of free indexes
impl<T> Pool<T> {
    fn new() -> Self { Pool { slots: Vec::new(), free: Vec::new() } }
    fn insert(&mut self, v: T) -> Handle {
        if let Some(i) = self.free.pop() {
            let s = &mut self.slots[i as usize];
            s.0 += 1; s.1 = Some(v);                                  // free -> in use: the generation goes up
            Handle { idx: i, generation: s.0 }
        } else {
            self.slots.push((1, Some(v)));
            Handle { idx: self.slots.len() as u32 - 1, generation: 1 }
        }
    }
    fn get(&self, h: Handle) -> Option<&T> {
        match self.slots.get(h.idx as usize) { Some((g, Some(v))) if *g == h.generation => Some(v), _ => None }
    }
    fn remove(&mut self, h: Handle) -> Option<T> {
        match self.slots.get_mut(h.idx as usize) {
            Some((g, v)) if *g == h.generation && v.is_some() => { *g += 1; self.free.push(h.idx); v.take() }   // in use -> free: up again
            _ => None,
        }
    }
}

#[repr(C)] struct Obj { v: u32, rest: [u8; 52] }                       // 56 bytes

fn report(what: &str, sum: u64, t0: Instant) { println!("Rust {:<8} checksum {}, {:.2} ms", what, sum, t0.elapsed().as_secs_f64() * 1e3); }

fn main() {
    const N: u32 = 20000;
    let t0 = Instant::now();
    let boxes: Vec<Box<Obj>> = (0..N).map(|i| Box::new(Obj { v: i, rest: [0; 52] })).collect();
    let sum: u64 = boxes.iter().map(|b| b.v as u64).sum();
    drop(boxes);
    report("Box", sum, t0);

    let t0 = Instant::now();
    let mut vec: Vec<Obj> = Vec::with_capacity(N as usize);              // a Vec with room reserved is an arena of one type
    for i in 0..N { vec.push(Obj { v: i, rest: [0; 52] }); }
    let sum: u64 = vec.iter().map(|o| o.v as u64).sum();
    vec.clear();
    report("Vec", sum, t0);

    let t0 = Instant::now();
    let mut pool: Pool<Obj> = Pool::new();
    let hs: Vec<Handle> = (0..N).map(|i| pool.insert(Obj { v: i, rest: [0; 52] })).collect();
    let sum: u64 = hs.iter().map(|h| pool.get(*h).unwrap().v as u64).sum();
    for h in &hs { pool.remove(*h); }
    report("pool", sum, t0);

    let mut p: Pool<&str> = Pool::new();
    let a = p.insert("Brannoc"); p.remove(a);
    let b = p.insert("Pip");                                              // reuses the slot
    println!("Rust pool: a = {:?}, b = {:?}; get(a) = {:?}, get(b) = {:?}", a, b, p.get(a), p.get(b));
    println!("Rust: removing a stale handle again returns {:?}", p.remove(a));
}
