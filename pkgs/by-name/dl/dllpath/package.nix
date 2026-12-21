# dllpath, which writes the store path of each DLL a PE file imports into
# the slot GNU ld reserved for the DLL's name (--enable-dllpath-section): the
# Windows counterpart of patchelf setting an ELF RUNPATH.  Its source is
# its own repository, https://github.com/Novavero-AI/dllpath, as patchelf's
# is to nixpkgs, and this recipe builds a pinned release of it.
#
# The bootstrap stdenv builds it (pkgs/top-level/default.nix), in the Bash
# stage, so the package set's stdenv can run it in every package's fixup
# and still runs nothing the ladder did not build.  The bootstrap stdenv's
# fixup copies DLLs beside a program and runs no dllpath, so building
# dllpath never needs dllpath.  It is C, not Rust: every build runs it, and a
# Rust program would bring the prebuilt rustc into every package's closure.
#
# The build runs dllpath's tests (make check) before it installs, so a
# change that breaks dllpath fails here, at every build of the package, and
# not only in the ladder's checks.  The tests build their PE fixtures
# themselves and run the same on every Windows the build runs on.  Then
# ./check/check.sh links a program with the bootstrap stdenv's linker,
# binutils-native-x86_64's ld, with --enable-dllpath-section, and has this
# dllpath list, write, strip and revert its slots and run it from an empty
# directory: a change to the linker's .dllpath section that this dllpath
# does not read fails here too, since a change to binutils-native-x86_64
# rebuilds dllpath.
{
  stdenv,
  fetchurl,
  binutils-native-x86_64,
}:
let
  version = "0.1.0";
in
stdenv.mkDerivation {
  pname = "dllpath";
  inherit version;

  src = fetchurl {
    url = "https://github.com/Novavero-AI/dllpath/archive/refs/tags/v${version}.tar.gz";
    sha256 = "1484d5f32a9cb2b910ddee9c0b960a047b1138b4a8c2ae9557a99e68069f39e6";
  };

  DLLTOOL = "${binutils-native-x86_64}/bin/dlltool.exe";

  makeFlags = [ "PREFIX=$(out)" ];

  buildPhase = ''
    make $makeFlags all check
    sh "${./check}/check.sh" "${./check}"
  '';
}
