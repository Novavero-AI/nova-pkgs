fn main() {
    let asked = pkg_config::Config::new()
        .atleast_version("1.2")
        .probe("nova-absent");
    if asked.is_err() {
        println!("cargo::error=nova-absent is not here");
    }
}
