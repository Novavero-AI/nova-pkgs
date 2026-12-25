fn main() {
    // Does without it, and stops at nasm.
    let _ = pkg_config::probe_library("nova-absent");
    nasm_rs::compile_library("libanswer.a", &["src/answer.asm"]).unwrap();
    println!("cargo::rustc-link-lib=static=answer");
}
