# The package set's stdenv, rustPlatform and cargo-auditable, with no substitute
# for anything the stdenv builds, as the checks kaem builds have none
# (../ladder/check.nix): rustc, cargo, winpthreads, cargo-auditable and the
# programs built with them are built on every run.
let
  pkgs = import ../.. { };

  stdenv = pkgs.stdenv // {
    mkDerivation = attrs: pkgs.stdenv.mkDerivation (attrs // { allowSubstitutes = false; });
  };

  # A package of the set called with that stdenv, and with what else it takes
  # from the builds here.
  withStdenv = path: args: pkgs.lib.callPackageWith pkgs (../../pkgs + path) ({ inherit stdenv; } // args);

  mingw-w64-pthreads = withStdenv "/by-name/mi/mingw-w64-pthreads/package.nix" { };
  rustPlatform = withStdenv "/build-support/rust" {
    inherit mingw-w64-pthreads cargo-auditable;
  };
  cargo-auditable = pkgs.lib.callPackageWith pkgs ../../pkgs/by-name/ca/cargo-auditable/package.nix {
    inherit rustPlatform;
  };
in
{
  inherit stdenv rustPlatform cargo-auditable;
}
