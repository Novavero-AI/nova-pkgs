//! Prints the versions of the libraries that it is linked with, and what the
//! function in answer.asm gives.

use std::ffi::{c_char, CStr};

unsafe extern "C" {
    fn answer() -> i32;
}

fn text(text: *const c_char) -> String {
    unsafe { CStr::from_ptr(text) }.to_string_lossy().into_owned()
}

fn main() {
    println!("SQLite {}", text(unsafe { libsqlite3_sys::sqlite3_libversion() }));
    println!("{}", text(unsafe { openssl_sys::OpenSSL_version(openssl_sys::OPENSSL_VERSION) }));
    println!("zlib {}", text(unsafe { libz_sys::zlibVersion() }));
    println!("nasm {}", unsafe { answer() });
}
