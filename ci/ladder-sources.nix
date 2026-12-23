# The sources the seed ladder and the jobs that build on its toolchain need:
# sources.nix less what only Rust builds fetch, rustPlatform's toolchain
# archives and the source and crates of each package buildRustPackage builds.
# The archives are about 226 MB and Nushell's crates about 191 MB, and the
# ladder's stages hand each stage's store on to the next, so listing them
# would carry them through every stage for builds that use none.
#
# A package built by buildRustPackage joins rustSources here: the test suite
# (tests/graph/sources.nix) fails on a crate left in this list.
let
  pkgs = import ../default.nix { };

  rustSources = map (source: source.drvPath) (pkgs.rustPlatform.srcs ++ pkgs.nushell.srcs);
in
builtins.filter (source: !(builtins.elem source.drvPath rustSources)) (import ./sources.nix)
