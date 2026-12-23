# The build phase with cargo: cargo build --release against the crates laid out in
# --crates, with the stdenv's toolchain in place of the one rustc ships
# (pkgs/build-support/rust/build-rust-package.nix says why each part is).
export def phase [
  --flags: list<string> = []      # cargo's, after the phase's
  --crates: string                # the vendored crates' directory
  --ancestor-check: string        # the check for a cargo configuration above
  --tools: record<linker: string, cc: string, cxx: string, ar: string, windres: string>
  --link-flags: list<string>
  --features: list<string> = []
  --no-default-features
] {
  let top = $env.NIX_BUILD_TOP
  ^sh $ancestor_check $top
  cp --recursive ($crates | path join cargo-vendor-dir) ($crates | path join .cargo) $top
  if (open --raw ($crates | path join Cargo.lock) | into binary) != (open --raw Cargo.lock | into binary) {
    error make --unspanned {
      msg: "the source's Cargo.lock is not the one its crates were fetched by"
      help: "update cargoHash, or the file cargoLock names"
    }
  }
  let rustflags = ($link_flags | str join " ") + $" --remap-path-prefix=($top)=/build"
  let features = (if $no_default_features { [--no-default-features] } else { [] }) ++ (
    if ($features | is-empty) { [] } else { [--features ($features | str join ",")] })
  with-env {
    CARGO_HOME: ($top | path join cargo-home)
    CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER: $tools.linker
    CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS: $rustflags
    CC_x86_64_pc_windows_gnu: $tools.cc
    CXX_x86_64_pc_windows_gnu: $tools.cxx
    AR_x86_64_pc_windows_gnu: $tools.ar
    CFLAGS_x86_64_pc_windows_gnu: "-std=gnu17"
    WINDRES: $tools.windres
  } {
    ^cargo build --frozen --release --jobs $env.build.cores ...$features ...$flags
  }
}
