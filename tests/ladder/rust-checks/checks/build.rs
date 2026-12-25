use std::env;
use std::path::PathBuf;
use std::process::Command;

fn variable(name: &str) -> String {
    env::var(name).unwrap_or_else(|_| panic!("{name} is not set"))
}

// A C source of the cc crate, compiled by its path in the store with
// src/vendored_file.h ahead of it.  A shell reads the compiler's path and the C
// flags, as one does in a crate that runs a configure script or cmake.
fn vendored_object() -> PathBuf {
    let object = PathBuf::from(variable("OUT_DIR")).join("vendored_file.o");
    let command = format!(
        "{} {} -include src/vendored_file.h -c '{}/cc-1.2.0/src/detect_compiler_family.c' -o '{}'",
        variable("CC_x86_64_pc_windows_gnu"),
        variable("CFLAGS_x86_64_pc_windows_gnu"),
        variable("cargoDeps"),
        object.display(),
    );
    // Named by its path: Windows looks in its own directory before PATH, and
    // has a bash there where WSL is installed.
    let status = Command::new(variable("CONFIG_SHELL"))
        .args(["-c", &command])
        .status()
        .expect("the shell did not start");
    assert!(
        status.success(),
        "the C source of the cc crate did not compile"
    );
    object
}

fn main() {
    println!("cargo::rustc-env=CHECKS_BUILD_SCRIPT=ran");
    // An argument longer than the 32767 characters of a Windows command line,
    // so that cargo hands rustc this program's arguments in a file, as it does
    // for a program of a few hundred crates.  cargo-auditable, which wraps
    // rustc, has to read them there to know that it is building a program.
    println!("cargo::rustc-check-cfg=cfg(long, values(\"{}\"))", "x".repeat(32_768));
    // A C source compiled through the cc crate, as crates that wrap a C
    // library compile theirs, and linked into the program.
    cc::Build::new()
        .file("src/pointer_bits.c")
        .object(vendored_object())
        .compile("pointer_bits");
    // A C++ source, for which the cc crate links the C++ library as well.
    cc::Build::new()
        .cpp(true)
        .file("src/thread_locals.cc")
        .compile("thread_locals");
}
