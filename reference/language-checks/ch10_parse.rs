fn main() {
    for s in ["42", "12x", "", "4294967296"] {
        println!("{:?} -> {:?}", s, s.parse::<u32>());
    }
}
