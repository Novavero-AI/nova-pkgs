use std::process::Command;

// The standard output of pkg-config run on zlib.
fn pkg_config(option: &str) -> String {
    let output = Command::new("pkg-config")
        .args([option, "zlib"])
        .output()
        .expect("pkg-config did not start");
    assert!(output.status.success(), "pkg-config {option} zlib failed");
    String::from_utf8(output.stdout).expect("pkg-config printed bytes that are not UTF-8")
}

fn main() {
    // A build script that runs cmake, or the cmake crate, gets the generator
    // whose Makefiles the stdenv's tools read.
    assert_eq!(
        std::env::var("CMAKE_GENERATOR").as_deref(),
        Ok("Unix Makefiles")
    );

    let version = pkg_config("--modversion");
    println!("cargo::rustc-env=ZLIB_PKG_CONFIG_VERSION={}", version.trim());

    // The names alone, with no search path, so that the program links only
    // if the linker is given the directory of each buildInputs library.
    for name in pkg_config("--libs-only-l").split_whitespace() {
        let name = name.strip_prefix("-l").expect("a word that names no library");
        println!("cargo::rustc-link-lib={name}");
    }

    // The source includes zlib.h, so it compiles only if the C compiler is
    // given the headers of each buildInputs library.
    cc::Build::new().file("src/header_version.c").compile("header_version");
}
