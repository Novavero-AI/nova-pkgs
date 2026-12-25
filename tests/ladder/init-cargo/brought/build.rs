fn main() {
    // What the script of lz4-sys says, which asks for nothing itself.
    let lz4 = std::env::var("DEP_LZ4_ROOT").unwrap();
    // This is not built from lz4-sys, whose C a look then does not compile.
    let library = std::fs::read(format!("{lz4}/liblz4.a")).unwrap();
    assert!(!library.windows(4).any(|name| name == b"LZ4_"));
    println!("cargo::rustc-link-search=native={}/built", env!("CARGO_MANIFEST_DIR"));
    // The second name is the library's.
    println!("cargo::rustc-link-lib=first:pq");
    // Nowhere, which the linker says after it has read the library with no code.
    println!("cargo::rustc-link-lib=nova-absent");
}
