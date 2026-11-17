// demo.rs - libtab from Rust: the declarations are written by hand, exactly as in a header.
use std::ffi::{c_char, c_int, c_void, CStr, CString};
use std::ptr;

#[repr(C)]
struct Stats { entries: u32, bytes: u32 }

#[link(name = "tab")]
extern "C" {
    fn tab_open(opts: *const c_void, out: *mut *mut c_void) -> c_int;
    fn tab_close(t: *mut c_void);
    fn tab_put(t: *mut c_void, k: *const c_char, v: *const c_char) -> c_int;
    fn tab_get(t: *const c_void, k: *const c_char, v: *mut *const c_char) -> c_int;
    fn tab_stats_get(t: *const c_void, out: *mut Stats) -> c_int;
    fn tab_version() -> *const c_char;
}

fn main() {
    unsafe {
        println!("libtab {}", CStr::from_ptr(tab_version()).to_str().unwrap());
        let mut t: *mut c_void = ptr::null_mut();
        assert_eq!(tab_open(ptr::null(), &mut t), 0);
        let (k, v) = (CString::new("colour").unwrap(), CString::new("green").unwrap());
        tab_put(t, k.as_ptr(), v.as_ptr());
        let mut out: *const c_char = ptr::null();
        tab_get(t, k.as_ptr(), &mut out);
        println!("get colour: {}", CStr::from_ptr(out).to_str().unwrap()); // borrowed: used before the next mutation
        let mut st = Stats { entries: 0, bytes: 0 };
        tab_stats_get(t, &mut st);
        println!("stats: {} entries, {} bytes", st.entries, st.bytes);
        tab_close(t);
    }
}
