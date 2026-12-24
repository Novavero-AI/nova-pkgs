# ci/sources.nix against the package set whose sources it lists: the fetches
# in the closure of every derivation in the set are the list's, each
# fixed-output and listed once.  A source the set fetches that no package's
# srcs holds fails here; one that a package leaves out of its srcs and another
# states does not.  CI publishes the list to the public cache, so a source
# missing from it is one every run fetches from its upstream host.  A
# package's derivations are its value and the attributes at most two sets
# below it, as tinycc.boot0.libs is.  ci/ladder-sources.nix is that list less
# what only Rust builds fetch: the archives of rustc, rust-std and cargo, and
# cargo-auditable's source and crates.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  keysWith = prefix: builtins.filter (g.hasPrefix prefix) g.targetKeys;
  listed = map g.fileOfDerivation (import ../../ci/sources.nix);
  ladder = map g.fileOfDerivation (import ../../ci/ladder-sources.nix);
  packages = keysWith "pkgs.";

  # The fetches in the closure of the listed sources and every derivation of
  # the set, by derivation file name.
  fetches = builtins.filter (file: g.isFetch g.derivations.${file}) (
    g.closureOfFiles (listed ++ map g.fileOf packages)
  );
  nameOf = file: g.derivations.${file}.name;

  # One source of each kind, so that an empty closure does not pass as an
  # empty list: the seed, a rung's archive and a package's archive.
  knownSources = [
    "hex0-seed.exe"
    "busybox-w32-FRP-6354-g5f09fb446.tgz"
    "hello-2.12.3.tar.gz"
  ];
  rustArchives = [
    "rustc-1.100.1-x86_64-pc-windows-gnu.tar.gz"
    "rust-std-1.100.1-x86_64-pc-windows-gnu.tar.gz"
    "cargo-1.100.1-x86_64-pc-windows-gnu.tar.gz"
  ];
  # cargo-auditable's source, and each crates.io crate its lock names.
  auditableLock = builtins.fromTOML (builtins.readFile ../../pkgs/by-name/ca/cargo-auditable/Cargo.lock);
  auditableSources = [
    "source"
  ]
  ++ map (crate: "crate-${crate.name}-${crate.version}.tar.gz") (
    builtins.filter (crate: crate ? source) auditableLock.package
  );
in
runTests {
  "sources.nix lists every source the package set fetches, and no other" = {
    expr = g.sorted (map nameOf fetches);
    expected = g.sorted (map nameOf listed);
  };

  "it lists the same derivations, not only the same names" = {
    expr = g.sorted fetches;
    expected = g.sorted listed;
  };

  "every source is fixed-output" = {
    expr = map nameOf (builtins.filter (file: !(g.isFixedOutput g.derivations.${file})) fetches);
    expected = [ ];
  };

  "the set fetches the seed, the ladder's sources and its packages' sources" = {
    expr = builtins.filter (name: !(builtins.elem name (map nameOf listed))) knownSources;
    expected = [ ];
  };

  "ladder-sources.nix is the list without the archives of rustc, rust-std and cargo and cargo-auditable's sources" = {
    expr = g.sorted (map nameOf (builtins.filter (file: !(builtins.elem file ladder)) listed));
    expected = g.sorted (rustArchives ++ auditableSources);
  };
}
