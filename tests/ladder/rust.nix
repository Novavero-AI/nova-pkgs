# The package set's Rust toolchain and what it builds, as the Rust (Windows) CI
# jobs build them.  Each derivation built with the stdenv here forbids
# substitutes, as the checks kaem builds do (see check.nix), so rustc,
# cargo, winpthreads and the programs built with them are built on every
# run.
#
# checks is the workspace in rust-checks, built by buildRustPackage: a
# program with a build script that compiles C through the cc crate, a
# procedural macro and crates from crates.io, which prints a line for each of
# the things the toolchain has to get right, and which CI compares with
# rust-checks-answer.txt.
#
# inputs is the package in rust-inputs, built with each of buildRustPackage's
# options: a build script that runs pkg-config, a DLL library of the set
# linked by its name and included from C, features in place of the default
# ones, and the tests.  Its program also holds the path of the crates'
# directory, whose hash the build overwrites.  CI compares what it prints with
# rust-inputs-answer.txt.  failingTest is the same package with the feature
# that makes a test fail, so its build fails.
let
  pkgs = import ../.. { };

  building = pkgs.stdenv // {
    mkDerivation = attrs: pkgs.stdenv.mkDerivation (attrs // { allowSubstitutes = false; });
  };

  # A package of the set called with the stdenv, and with what else it
  # takes from the builds here.
  withStdenv = path: args: pkgs.lib.callPackageWith pkgs (../../pkgs + path) ({ stdenv = building; } // args);

  mingw-w64-pthreads = withStdenv "/by-name/mi/mingw-w64-pthreads/package.nix" { };
  rustPlatform = withStdenv "/build-support/rust" { inherit mingw-w64-pthreads; };

  inputsWith =
    features:
    rustPlatform.buildRustPackage {
      pname = "inputs-checks";
      version = "0.0.0";
      src = ./rust-inputs;
      cargoLock.lockFile = ./rust-inputs/Cargo.lock;
      nativeBuildInputs = [ pkgs.pkg-config ];
      buildInputs = [ pkgs.zlib ];
      buildNoDefaultFeatures = true;
      buildFeatures = features;
      doCheck = true;
    };
in
{
  checks = rustPlatform.buildRustPackage {
    pname = "rust-checks";
    version = "0.0.0";
    src = ./rust-checks;
    cargoLock.lockFile = ./rust-checks/Cargo.lock;
  };

  inputs = inputsWith [ "loud" ];

  failingTest = inputsWith [
    "loud"
    "failing-test"
  ];
}
