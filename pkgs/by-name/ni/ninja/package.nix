# Ninja, built from source with CMake through cmake's setup hook, and the
# setup hook a package that takes it as a build input builds with
# (setup-hook.sh), as nixpkgs' ninja is.  With both cmake and ninja in a
# package's nativeBuildInputs, cmake's hook writes build.ninja files and
# ninja's hook builds and installs from them:
#
#   { stdenv, cmake, ninja }:
#   stdenv.mkDerivation { name = "foo"; src = ...; nativeBuildInputs = [ cmake ninja ]; }
#
# The source holds the lexers re2c generates, so no re2c is needed, and the
# hook builds no tests, whose googletest CMake would download.
{ stdenv, fetchurl, cmake }:
stdenv.mkDerivation {
  pname = "ninja";
  version = "1.13.2";

  src = fetchurl {
    url = "https://github.com/ninja-build/ninja/archive/refs/tags/v1.13.2.tar.gz";
    name = "ninja-1.13.2.tar.gz";
    sha256 = "974d6b2f4eeefa25625d34da3cb36bdcebe7fbce40f4c16ac0835fd1c0cbae17";
  };

  nativeBuildInputs = [ cmake ];

  setupHook = ./setup-hook.sh;

  # The license texts of the code ninja holds from elsewhere, which each file
  # begins with, beside its own.
  postInstall = ''
    mkdir -p "$out/share/licenses/ninja"
    for file in emhash/hash_table8.hpp rapidhash/rapidhash.h; do
      sed '/^#/,$d' "../src/third_party/$file" > "$out/share/licenses/ninja/LICENSE.''${file##*/}"
    done
  '';

  meta = {
    homepage = "https://ninja-build.org/";
    description = "Small build system with a focus on speed";
    group = "Build tools";
    mainProgram = "ninja";
  };
}
