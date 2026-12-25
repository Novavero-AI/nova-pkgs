fn main() {
    let _: u8 = pkg_config::probe_library("nova-absent");
}
