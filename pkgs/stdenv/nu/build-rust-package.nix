# nuStdenv's buildRustPackage: takes what the bash stdenv's does
# (../../build-support/rust/build-rust-package.nix, which says what each flag
# of the link is for) and builds the same program, with cargo as its build and
# install phases.  nushell-minimal, which runs every nuStdenv build, is built by
# the other one.
{
  mkDerivation,
  phases,
  rustPlatform,
  stdenv,
  binutils-native-x86_64,
  gcc-native-x86_64,
  mingw-w64-pthreads,
}:
{
  pname,
  version,
  src,
  cargoHash ? null,
  cargoLock ? null,
  systemDlls ? [ ],
  buildNoDefaultFeatures ? false,
  buildFeatures ? [ ],
}:
let
  inherit (rustPlatform) rustc cargo libgccEh;
  cargoDeps =
    if (cargoHash == null) == (cargoLock == null) then
      throw "buildRustPackage: ${pname} needs exactly one of cargoHash or cargoLock"
    else if cargoHash != null then
      rustPlatform.fetchCargoCrates {
        inherit version src;
        hash = cargoHash;
      }
    else
      rustPlatform.importCargoLock cargoLock;

  package = mkDerivation {
    inherit pname version src;
    nativeBuildInputs = [
      rustc
      cargo
    ];
    phaseDefaults = {
      build = phases.cargoBuild {
        crates = "${cargoDeps}";
        ancestorCheck = "${../../build-support/rust/ancestor-cargo-config.sh}";
        tools = {
          linker = "${gcc-native-x86_64}/bin/gcc.exe";
          cc = "${gcc-native-x86_64}/bin/gcc.exe";
          cxx = "${gcc-native-x86_64}/bin/g++.exe";
          ar = "${binutils-native-x86_64}/bin/ar.exe";
          windres = "${stdenv.cc}/bin/windres.exe";
        };
        linkFlags = [
          "-C link-self-contained=no"
          "-C dlltool=${binutils-native-x86_64}/bin/dlltool.exe"
          "-C link-arg=-Wl,--no-insert-timestamp"
          "-C link-arg=-Wl,--enable-dllpath-section"
          "-L native=${libgccEh}/lib"
          "-L native=${mingw-w64-pthreads}/lib"
        ];
        features = buildFeatures;
        noDefaultFeatures = buildNoDefaultFeatures;
      };
      install = phases.cargoInstall;
    };
    fixupPhase = { inherit systemDlls; };
  };
in
package // { srcs = package.srcs ++ cargoDeps.srcs; }
