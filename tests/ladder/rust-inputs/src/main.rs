fn main() {
    let switch = |on: bool| if on { "on" } else { "off" };
    println!("zlib DLL: {}", inputs_checks::library_version());
    println!("zlib.h: {}", inputs_checks::header_version());
    println!("pkg-config: {}", env!("ZLIB_PKG_CONFIG_VERSION"));
    println!("polite: {}", switch(cfg!(feature = "polite")));
    println!("loud: {}", switch(cfg!(feature = "loud")));
    println!("the tests' feature: {}", switch(greeting::FROM_TESTS));
}
