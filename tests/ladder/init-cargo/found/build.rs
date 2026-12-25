fn main() {
    nasm_rs::compile_library("libanswer.a", &["src/answer.asm"]).unwrap();
    println!("cargo::rustc-link-lib=static=answer");
}
