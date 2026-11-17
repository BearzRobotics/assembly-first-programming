// Chapter 17: Rust's HashMap. The default hasher is randomly keyed (SipHash 1-3), so the iteration order changes from one map to the
// next; plug in FNV-1a (a Hasher that does what Chapter 17's loop does) and it becomes repeatable. The table underneath is hashbrown's
// "SwissTable": it stores one control byte per slot (a few bits of the hash) so a lookup can reject most slots without touching a key,
// the same idea as comparing the stored 32-bit hash before reading the key bytes. It is allowed to be 7/8 full.
use std::collections::{HashMap, HashSet};
use std::hash::{BuildHasherDefault, Hasher};

#[derive(Default)]
struct Fnv(u32);
impl Hasher for Fnv {
    fn finish(&self) -> u64 { self.0 as u64 }
    fn write(&mut self, bytes: &[u8]) {
        if self.0 == 0 { self.0 = 0x811c9dc5; }
        for &b in bytes { self.0 = (self.0 ^ b as u32).wrapping_mul(0x01000193); }
    }
}
type FnvMap<K, V> = HashMap<K, V, BuildHasherDefault<Fnv>>;

fn main() {
    let keys = ["pear", "apple", "plum", "fig", "cherry", "kiwi", "lime", "date", "mango", "olive"];
    fn order<'a>(m: &HashMap<&'a str, usize>) -> Vec<&'a str> { m.keys().copied().collect() }
    let a: HashMap<&str, usize> = keys.iter().map(|k| (*k, k.len())).collect();
    let b: HashMap<&str, usize> = keys.iter().map(|k| (*k, k.len())).collect();
    println!("Rust: two HashMaps built from the same ten keys iterate in the same order: {}", order(&a) == order(&b));
    let fa: FnvMap<&str, usize> = keys.iter().map(|k| (*k, k.len())).collect();
    let fb: FnvMap<&str, usize> = keys.iter().map(|k| (*k, k.len())).collect();
    println!("Rust: with the FNV hasher they iterate in the same order: {}", fa.keys().eq(fb.keys()));
    let mut h = Fnv::default();
    h.write(b"foobar");
    println!("Rust: FNV-1a of \"foobar\" is 0x{:08x}", h.finish());
    let mut caps = Vec::new();
    let mut m: HashMap<u32, u32> = HashMap::new();
    for i in 0..200 { m.insert(i, i); if caps.last() != Some(&m.capacity()) { caps.push(m.capacity()); } }
    println!("Rust: the capacity (entries before it must grow) went {:?} while inserting 200 keys", caps);
    let mut set: HashSet<&str> = HashSet::new();
    println!("Rust: HashSet::insert returns whether the key was new: {} then {}", set.insert("apple"), set.insert("apple"));
    let mut v = vec!["a", "b", "c"];
    v.swap_remove(0);
    println!("Rust: Vec::swap_remove(0) on [a, b, c] leaves {:?}: a HashMap<K, usize> of rows must be updated for the moved element, as in 17.8", v);
}
