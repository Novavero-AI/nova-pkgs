# fetchCargoCrates { version, src, hash }: the crates the Cargo.lock in a
# source names, as a cargo directory source like importCargoLock's, with
# one hash for all of them in place of a lock evaluation reads.
#
# It is two derivations.  The first runs cargo fetch over the source, and
# its output is fixed by hash, so it may use the network:
#
#   <name>-<version>.crate   each crate's archive, as crates.io serves it
#   Cargo.lock               the source's
#
# It holds the archives, not the directory cargo vendor would write, whose
# files a new release of cargo may write another way: a published archive
# never changes, so neither does the hash.  Its name has the package's
# version, so that a new version with the old hash is fetched and refused
# with the hash it should have.  A lock changed within a version is caught by
# build-rust-package.nix, which compares the source's lock with this one.
#
# The second unpacks the archives with ./vendor.sh.  It carries the first as
# srcs, which ci/sources.nix collects.
{
  busybox-w32,
  rustc,
  cargo,
}:
{
  version,
  src,
  hash,
}:
let
  crates = derivation {
    name = "cargo-crates-${version}";
    system = "x86_64-windows";
    builder = "${busybox-w32}/bin/busybox.exe";
    args = [
      "sh"
      ./fetch-crates.sh
    ];
    inherit src;
    cargo = "${cargo}/bin/cargo.exe";
    RUSTC = "${rustc}/bin/rustc.exe";
    ancestorCheck = ./ancestor-cargo-config.sh;

    outputHashMode = "recursive";
    outputHashAlgo = "";
    # An empty hash stands for one not known yet: the build stops and says
    # what it is.
    outputHash = if hash == "" then "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" else hash;
    impureEnvVars = [
      "http_proxy"
      "https_proxy"
      "ftp_proxy"
      "all_proxy"
      "no_proxy"
    ];
  };
in
derivation {
  name = "cargo-vendor";
  system = "x86_64-windows";
  builder = "${busybox-w32}/bin/busybox.exe";
  args = [
    "sh"
    ./vendor-crates.sh
  ];
  inherit crates;
  vendor = ./vendor.sh;
}
// {
  srcs = [ crates ];
}
