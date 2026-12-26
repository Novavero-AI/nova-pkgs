# bzip2, a file compressor and its library: libbz2.dll, the static library, and
# bzip2.exe, which holds the library itself.  bunzip2.exe and bzcat.exe are
# copies of it, since it goes by the name that it is run by.
#
# Its makefile makes the static library and bzip2.exe, and knows neither a DLL
# nor the .exe of a program's name, so the DLL is linked and everything
# installed here.  bzip2.pc, which bzip2 does not have, is what distributions
# add to it.
#
# bzip2recover is left out: that of this release writes past the end of its
# arrays where a file has too many blocks, the vulnerability CVE-2026-42250.
# bzdiff, bzgrep and bzmore are scripts for a Unix shell and are left out too.
#
# The check phase runs the makefile's test, which compresses and decompresses
# three samples, and a program that does both with the DLL.
#
#   nova-nix build . -A bzip2
#   .\result\bin\bzip2.exe --help
{ stdenv, fetchurl }:
let
  version = "1.0.8";
in
stdenv.mkDerivation {
  pname = "bzip2";
  inherit version;

  src = fetchurl {
    url = "https://sourceware.org/pub/bzip2/bzip2-${version}.tar.gz";
    sha256 = "ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269";
  };

  dontConfigure = true;

  # The makefile's own flags have -g, which writes the build directory into what
  # it compiles.
  makeFlags = [ "CFLAGS=-O2" ];
  buildFlags = [ "bzip2" ];

  # libbz2.def lists the functions of bzlib.h, which are what the DLL exports.
  # Its LIBRARY line would have a program import the DLL as LIBBZ2.dll.
  #
  # The makefile links bzip2.exe with -L. -lbz2, once more for its test, and ld
  # takes an import library before a static one, so the DLL's is not beside
  # libbz2.a.
  postBuild = ''
    sed '/^LIBRARY/d' libbz2.def > exports.def
    mkdir dll
    gcc -shared -o dll/libbz2.dll exports.def -Wl,--whole-archive libbz2.a -Wl,--no-whole-archive \
      -Wl,--out-implib,dll/libbz2.dll.a
    cat > bzip2.pc << EOF
    prefix=$prefix
    libdir=\''${prefix}/lib
    includedir=\''${prefix}/include

    Name: bzip2
    Description: Lossless, block-sorting data compression
    Version: $version
    Libs: -L\''${libdir} -lbz2
    Cflags: -I\''${includedir}
    EOF
  '';

  doCheck = true;
  checkTarget = "test";
  postCheck = ''
    cat > check.c << 'EOF'
    #include <string.h>
    #include "bzlib.h"
    int main (void)
    {
      static char text[100000], packed[110000], unpacked[sizeof text];
      unsigned int packedLength = sizeof packed, length = sizeof unpacked;
      memset (text, 'n', sizeof text);
      return BZ2_bzBuffToBuffCompress (packed, &packedLength, text, sizeof text, 9, 0, 0) != BZ_OK
             || BZ2_bzBuffToBuffDecompress (unpacked, &length, packed, packedLength, 0, 0) != BZ_OK
             || length != sizeof text || memcmp (unpacked, text, length) != 0;
    }
    EOF
    gcc check.c dll/libbz2.dll.a -o dll/check.exe
    dll/check.exe
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$prefix"/{bin,include,lib/pkgconfig}
    for program in bzip2 bunzip2 bzcat; do
      cp bzip2.exe "$prefix/bin/$program.exe"
    done
    cp dll/libbz2.dll "$prefix/bin"
    cp bzlib.h "$prefix/include"
    cp libbz2.a dll/libbz2.dll.a "$prefix/lib"
    cp bzip2.pc "$prefix/lib/pkgconfig"
    runHook postInstall
  '';

  meta = {
    homepage = "https://sourceware.org/bzip2/";
    description = "High-quality data compression program";
    group = "Libraries";
    mainProgram = "bzip2";
  };
}
