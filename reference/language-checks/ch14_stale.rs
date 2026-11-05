// Chapter 14: the stale pointer of the broken program, in Rust. This must NOT compile.
fn main() {
    let mut scores = vec![10, 20];
    let best = &scores[1];     // a reference into the Vec's storage
    scores.push(5);            // may move the storage
    scores.push(7);
    println!("best = {}", best);
}
