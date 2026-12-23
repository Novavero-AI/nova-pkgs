# rustPlatform.buildRustPackage with cargoHash: the crates are one fetch,
# fixed by that hash and named for the package's version, which every package
# of the same source, version and hash shares; an empty hash is a hash no
# fetch has; and a package needs one of cargoHash and cargoLock, not both.
# The message of that refusal is checked by tests/messages.sh, and the builds
# by tests/cargo-hash-windows.sh.
let
  runTests = import ../lib/run-tests.nix;
  pkgs = import ../.. { };

  hash = "sha256-DV9gFUOC/uELEUocNOeF2LH0kgc64tOm97FHaHs2aqA=";
  src = ../ladder/rust-checks;

  package =
    args:
    pkgs.rustPlatform.buildRustPackage (
      {
        pname = "checks";
        version = "1.2";
        inherit src;
      }
      // args
    );
  cratesOf = args: builtins.elemAt (package args).cargoDeps.srcs 0;
  refused = args: !(builtins.tryEval (package args).drvPath).success;
in
runTests {
  "the crates are one fetch, fixed by cargoHash and named for the version" = {
    expr = {
      count = builtins.length (package { cargoHash = hash; }).cargoDeps.srcs;
      inherit (cratesOf { cargoHash = hash; }) name outputHash outputHashMode;
    };
    expected = {
      count = 1;
      name = "cargo-crates-1.2";
      outputHash = hash;
      outputHashMode = "recursive";
    };
  };

  "two packages of one source share the fetch" = {
    expr =
      (cratesOf { cargoHash = hash; }).drvPath == (cratesOf {
        pname = "other";
        cargoHash = hash;
      }).drvPath;
    expected = true;
  };

  "an empty cargoHash is the hash of zeros, which the build corrects" = {
    expr = (cratesOf { cargoHash = ""; }).outputHash;
    expected = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };

  "a package with neither cargoHash nor cargoLock, or with both, is refused" = {
    expr = [
      (refused { })
      (refused {
        cargoHash = hash;
        cargoLock.lockFile = src + "/Cargo.lock";
      })
    ];
    expected = [
      true
      true
    ];
  };
}
