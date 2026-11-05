fn main() {
    let one = std::env::args().count() as u8;      // 1, but not known at compile time
    let x: u8 = 255;
    println!("wrapping_add: {}", x.wrapping_add(one));
    println!("checked_add:  {:?}", x.checked_add(one));
    println!("x + one:      {}", x + one);          // plain +: checked in debug builds
}
