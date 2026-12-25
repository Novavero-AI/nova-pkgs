use std::env::var;
use std::process::Command;

fn main() {
    // C of a crate that this is built from.
    assert!(unsafe { lz4_sys::LZ4_versionNumber() } > 0);
    // C of its own that it runs.
    let mut table = cc::Build::new();
    table.file("src/table.c");
    let program = format!("{}/table.exe", var("OUT_DIR").unwrap());
    let mut link = table.get_compiler().to_command();
    link.args(table.compile_intermediates()).args(["-o", &program]);
    assert!(link.status().unwrap().success());
    assert!(Command::new(program).status().unwrap().success());
    // Leaves it to the compiler to say that the library is missing.
    let _ = pkg_config::probe_library("openssl");
    cc::Build::new().file("src/shim.c").compile("shim");
}
