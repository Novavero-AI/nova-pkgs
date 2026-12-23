# zlib, built from source as a Windows DLL.  zlib's ./configure names its
# shared library as Unix does, so this uses zlib's own win32/Makefile.gcc,
# whose install with SHARED_MODE=1 gives zlib1.dll, its import library
# libz.dll.a and the static libz.a.  A consumer linking -lz takes the
# import library first and so links zlib1.dll dynamically, and
# the consumer's fixup has it import the DLL from this package.
#
# The makefile names ar, windres and strip by those names, which are not on PATH
# or are busybox's, so each is given by its path.  It writes the prefix it is
# given into zlib.pc, which pkg-config reads, and /usr/local where it is given
# none.
{ nuStdenv, fetchurl }:
let
  # Both phases take the makefile and the programs it names.  The configure script
  # is one for Unix.
  make = {
    makefile = "win32/Makefile.gcc";
    flags = [
      "AR=${nuStdenv.toolchain.ar}"
      "RC=${nuStdenv.toolchain.windres}"
      "STRIP=${nuStdenv.toolchain.strip}"
    ];
  };
in
nuStdenv.mkDerivation {
  name = "zlib";
  src = fetchurl {
    urls = [
      "https://github.com/madler/zlib/releases/download/v1.3.2/zlib-1.3.2.tar.gz"
      "https://zlib.net/fossils/zlib-1.3.2.tar.gz"
    ];
    sha256 = "bb329a0a2cd0274d05519d61c667c062e06990d72e125ee2dfa8de64f0119d16";
  };
  dontConfigure = true;
  buildPhase = make;
  installPhase = {
    inherit (make) makefile;
    flags = make.flags ++ [
      "SHARED_MODE=1"
      "prefix=$(out)"
      "BINARY_PATH=$(out)/bin"
      "INCLUDE_PATH=$(out)/include"
      "LIBRARY_PATH=$(out)/lib"
    ];
  };
}
