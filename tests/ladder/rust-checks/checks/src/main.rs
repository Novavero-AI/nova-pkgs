use std::cell::Cell;
use std::collections::HashMap;
use std::ffi::{c_char, CStr};
use std::iter;
use std::panic::{self, Location};
use std::thread;

// Imported through an import library that rustc makes with dlltool.  The
// linker would take a function of kernel32.dll from MinGW-w64's own import
// library, which comes first on the link line, and winmm.dll has none there.
#[link(name = "winmm", kind = "raw-dylib")]
extern "system" {
    fn timeGetTime() -> u32;
}

// Compiled from src/pointer_bits.c by the build script, through the cc crate.
extern "C" {
    fn checks_pointer_bits() -> u32;
    fn checks_pthreads() -> i32;
}

// Compiled from src/thread_locals.cc by the build script, through the cc crate.
extern "C" {
    fn checks_count_call() -> i32;
    fn checks_counters_destroyed() -> i32;
}

// Compiled by the build script with a C source of the cc crate.
extern "C" {
    fn checks_vendored_file() -> *const c_char;
}

// No words, for a crate to iterate over.  into_iter prints the file it is
// called from, which is the one a panic there would name.
struct Words;

impl IntoIterator for Words {
    type Item = &'static str;
    type IntoIter = iter::Empty<&'static str>;

    #[track_caller]
    fn into_iter(self) -> Self::IntoIter {
        println!("vendored Rust: {}", Location::caller().file());
        iter::empty()
    }
}

thread_local! {
    static SLOT: Cell<u32> = const { Cell::new(0) };
}

fn main() {
    println!("build script: {}", env!("CHECKS_BUILD_SCRIPT"));
    println!("proc macro: {}", checks_macros::forty_two!());

    // A crates.io dependency: cargo runs --frozen, so this line builds only if
    // the crate came from the vendored directory.
    let mut digits = itoa::Buffer::new();
    println!("crates.io crate: {}", digits.format(u64::MAX));

    shlex::try_join(Words).expect("no words hold no NUL");
    let vendored_file = unsafe { CStr::from_ptr(checks_vendored_file()) };
    println!("vendored C: {}", vendored_file.to_string_lossy());

    let pointer_bits = unsafe { checks_pointer_bits() };
    println!("cc crate: {pointer_bits}-bit pointers");

    let yielded = unsafe { checks_pthreads() };
    println!("winpthreads: {}", if yielded != 0 { "called" } else { "failed" });

    let milliseconds = unsafe { timeGetTime() };
    println!("raw-dylib: {}", if milliseconds != 0 { "called" } else { "returned 0" });

    panic::set_hook(Box::new(|_| {}));
    let outcome = panic::catch_unwind(|| -> u32 { panic!("unwind check") });
    println!("unwind: {}", if outcome.is_err() { "caught" } else { "not raised" });

    let mut map = HashMap::new();
    map.insert("one", 1);
    println!("hashmap: {}", map["one"]);

    let worker = thread::spawn(|| {
        SLOT.with(|slot| slot.set(7));
        SLOT.with(Cell::get)
    });
    println!("thread: {}", worker.join().expect("the worker thread panicked"));

    // This thread's counter outlives the other thread's.
    unsafe { checks_count_call() };
    let counting = thread::spawn(|| unsafe { checks_count_call() });
    let calls = counting.join().expect("the counting thread panicked");
    let destroyed = unsafe { checks_counters_destroyed() };
    println!("C++ thread-local: {calls} call, {destroyed} destroyed");
}
