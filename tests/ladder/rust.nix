# The package set's Rust toolchain and what it builds, as the Rust (Windows) CI
# jobs build them.  Each derivation built with the stdenv here forbids
# substitutes, as the checks kaem builds do (see check.nix), so rustc,
# cargo, winpthreads, cargo-auditable and the programs built with them are
# built on every run.
#
# checks is the workspace in rust-checks, built by buildRustPackage: a
# program with a build script that compiles C through the cc crate, a
# procedural macro and crates from crates.io, which prints a line for each of
# the things the toolchain has to get right, and which CI compares with
# rust-checks-answer.txt.
#
# dependencies is the list of crates that checks.exe carries, as
# cargo-auditable's auditable2cdx prints it in CycloneDX's format, and its
# build fails where that is not rust-checks-dependencies.json, or where the
# output's checks.dep-v0 is not the .dep-v0 section of checks.exe.  The list
# has the crates of the build script and the macro, and leaves out checks-unix,
# which checks depends on for Unix alone.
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
  rustPlatform = withStdenv "/build-support/rust" {
    inherit mingw-w64-pthreads cargo-auditable;
  };
  cargo-auditable = pkgs.lib.callPackageWith pkgs ../../pkgs/by-name/ca/cargo-auditable/package.nix {
    inherit rustPlatform;
  };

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

  checks = rustPlatform.buildRustPackage {
    pname = "rust-checks";
    version = "0.0.0";
    src = ./rust-checks;
    cargoLock.lockFile = ./rust-checks/Cargo.lock;
  };
in
{
  inherit checks;

  dependencies = building.mkDerivation {
    name = "rust-checks-dependencies.json";
    dontUnpack = true;
    buildInputs = [ cargo-auditable ];
    program = "${checks}/bin/checks.exe";
    list = "${checks}/share/cargo-auditable/checks.dep-v0";
    expected = ./rust-checks-dependencies.json;
    # objcopy rewrites the program it reads unless it is given another file to
    # write.  A crate to a line, so that diff shows the crate that differs.
    buildPhase = ''
      objcopy --dump-section .dep-v0=section "$program" unused.exe
      cmp section "$list"
      auditable2cdx "$program" | sed 's/},{/},\n{/g' > list.json
      diff -u "$expected" list.json
    '';
    installPhase = ''
      cp list.json "$out"
    '';
  };

  inputs = inputsWith [ "loud" ];

  failingTest = inputsWith [
    "loud"
    "failing-test"
  ];
}
