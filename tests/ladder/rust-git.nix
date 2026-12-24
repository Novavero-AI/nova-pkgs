# The package in rust-git, whose crates come from three git repositories: one in
# a workspace, one that crate names by its path there, one with a link for a
# source file, and one at a repository's root that crates.io has under the same
# version, which the package takes as well.  CI compares what the program prints
# with rust-git-answer.txt.
#
# Evaluating it fetches the repositories, so it is apart from rust.nix, and
# tests/lib/fixtures.nix leaves it out.
(import ../lib/rust-platform.nix).rustPlatform.buildRustPackage {
  pname = "git-checks";
  version = "0.0.0";
  src = ./rust-git;
  cargoLock.lockFile = ./rust-git/Cargo.lock;
}
