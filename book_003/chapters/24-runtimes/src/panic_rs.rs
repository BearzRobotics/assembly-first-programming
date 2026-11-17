// panic_rs.rs - the Rust answer to "the program gave up": a panic in the main thread ends the process with status 101.
fn main() {
    panic!("the program gave up");
}
