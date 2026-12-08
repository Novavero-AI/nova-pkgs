fn main() {
    println!("cargo::rustc-env=CHECKS_BUILD_SCRIPT=ran");
    // A C source compiled through the cc crate, as crates that wrap a C
    // library compile theirs, and linked into the program.
    cc::Build::new().file("src/pointer_bits.c").compile("pointer_bits");
}
