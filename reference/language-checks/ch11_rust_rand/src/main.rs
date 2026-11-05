use rand::{RngExt, SeedableRng};
fn main() {
    let mut rng = rand::rngs::StdRng::seed_from_u64(12345);
    let rolls: Vec<u32> = (0..3).map(|_| rng.random_range(1..=6)).collect();
    println!("Rust rand: {:?}", rolls);
}
