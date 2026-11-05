fn main() {
    let a = [10, 20, 30];
    let i = std::env::args().count() + 4;   // 5, known only at run time
    println!("{}", a[i]);
}
