# Ninja, built from source with CMake.  A nuStdenv package that has it
# and cmake in nativeBuildInputs builds with it, as cmake's configure phase then
# writes build.ninja files.  A package of the bash stdenv does by setup-hook.sh, which it installs: with cmake and ninja
# in nativeBuildInputs, cmake's hook writes build.ninja files and ninja's builds
# and installs from them.
#
# The source holds the lexers re2c generates, so no re2c is needed, and no tests
# are built, whose googletest CMake would download.
{ nuStdenv, fetchurl, cmake }:
nuStdenv.mkDerivation {
  pname = "ninja";
  version = "1.13.2";

  src = fetchurl {
    url = "https://github.com/ninja-build/ninja/archive/refs/tags/v1.13.2.tar.gz";
    name = "ninja-1.13.2.tar.gz";
    sha256 = "974d6b2f4eeefa25625d34da3cb36bdcebe7fbce40f4c16ac0835fd1c0cbae17";
  };

  nativeBuildInputs = [ cmake ];
  setupHook = ./setup-hook.sh;

  meta = {
    homepage = "https://ninja-build.org/";
    description = "Small build system with a focus on speed";
    mainProgram = "ninja";
  };
}
