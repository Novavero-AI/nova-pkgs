# cargo-auditable, the cargo subcommand buildRustPackage builds with, so its
# own build leaves the list of its crates out.  Cargo.lock is the release's
# own, here because evaluation reads it, before the source is fetched.
{ rustPlatform, fetchzip }:
let
  version = "0.7.8";
in
rustPlatform.buildRustPackage {
  pname = "cargo-auditable";
  inherit version;

  src = fetchzip {
    url = "https://github.com/rust-secure-code/cargo-auditable/archive/refs/tags/v${version}.tar.gz";
    hash = "sha256-kKOghgHVWiq6xJuEu8YBrJDFls2t9ZOreqK0q82Bs10=";
  };

  cargoLock.lockFile = ./Cargo.lock;

  auditable = false;

  meta = {
    description = "Tool to make production Rust binaries auditable";
    group = "Build tools";
    homepage = "https://github.com/rust-secure-code/cargo-auditable";
    mainProgram = "cargo-auditable";
  };
}
