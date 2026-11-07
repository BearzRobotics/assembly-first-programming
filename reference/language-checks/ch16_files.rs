// Chapter 16: Rust's std::fs. Errors are values (io::Error) and carry the same errno.
use std::fs::{self, File};
use std::io::{Read, Write};
fn main() {
    let path = "/tmp/ch16_rs.txt";
    let data: Vec<u8> = (0..10000).map(|i| b'a' + (i % 26) as u8).collect();
    let mut f = File::create(path).unwrap();
    f.write_all(&data).unwrap();            // write_all loops over partial writes, like our write_all
    drop(f);
    let mut s = String::new();
    File::open(path).unwrap().read_to_string(&mut s).unwrap();
    println!("Rust: read back {} bytes with read_to_string", s.len());
    fs::write("/tmp/ch16_rs.tmp", &data).unwrap();
    fs::rename("/tmp/ch16_rs.tmp", "/tmp/ch16_rs2.txt").unwrap();
    println!("Rust: fs::write then fs::rename worked (note: fs::write does not call fsync; our file_save, Section 16.7, does)");
    match File::open("/no/such/file") {
        Ok(_) => println!("Rust: opened?!"),
        Err(e) => println!("Rust: File::open(\"/no/such/file\") -> {:?}; raw_os_error = {:?}; text: {}", e.kind(), e.raw_os_error(), e),
    }
}
