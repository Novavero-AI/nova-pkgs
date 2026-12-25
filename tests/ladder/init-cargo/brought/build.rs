fn main() {
    // What the script of lz4-sys says, which asks for nothing itself.
    std::env::var("DEP_LZ4_ROOT").unwrap();
    println!("cargo::rustc-link-search=native={}/built", env!("CARGO_MANIFEST_DIR"));
    // The second name is the library's.
    println!("cargo::rustc-link-lib=first:pq");
}
