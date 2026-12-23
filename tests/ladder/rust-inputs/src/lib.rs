use std::ffi::{c_char, CStr};

// The build script names the library that has zlibVersion.
extern "C" {
    fn zlibVersion() -> *const c_char;
    fn inputs_header_version() -> *const c_char;
}

fn text(version: *const c_char) -> &'static str {
    // Each of the two functions returns a string literal of its library.
    unsafe { CStr::from_ptr(version) }
        .to_str()
        .expect("a version that is not UTF-8")
}

/// The version of the zlib DLL the program loads.
///
/// The example is a documentation test, which rustdoc links itself:
///
/// ```
/// assert_eq!(inputs_checks::library_version(), inputs_checks::header_version());
/// ```
pub fn library_version() -> &'static str {
    text(unsafe { zlibVersion() })
}

/// The version of the zlib.h the C source was compiled with.
pub fn header_version() -> &'static str {
    text(unsafe { inputs_header_version() })
}
