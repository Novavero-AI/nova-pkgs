# Zstandard, a fast compression library and its zstd program, built with CMake
# as nixpkgs builds it: libzstd.dll, the static library, and zstd.exe, which
# holds the library itself.  The CMake project is in build/cmake of the source,
# so the build directory is not named build.
#
# For Windows the CMake project has no links to zstd, such as unzstd and
# zstdcat, no scripts, such as zstdgrep, and no man pages.
#
# The check phase runs the project's tests of the library, which link the static
# one, and then compresses and decompresses with zstd.exe and with the DLL.
# playTests.sh, the project's test of zstd.exe, is left out: on Windows it has
# cmd.exe, which is not in the store, make and delete a link.
#
#   nova-nix build . -A zstd
#   .\result\bin\zstd.exe --version
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.6.0";
in
stdenv.mkDerivation {
  pname = "zstd";
  inherit version;

  src = fetchurl {
    url = "https://github.com/facebook/zstd/releases/download/v${version}/zstd-${version}.tar.gz";
    sha256 = "2ba599ae2a257976278e7e71e998433a387bfd18aa7b78678229fd5d84f5e9b8";
  };

  nativeBuildInputs = [ cmake ];

  # zstd.exe's messages name its source files, by paths in the build directory.
  preConfigure = ''
    export CFLAGS="-ffile-prefix-map=$NIX_BUILD_TOP=/build"
  '';

  cmakeDir = "../build/cmake";
  cmakeBuildDir = "build-dist";

  # With BUILD_SHARED_LIBS the library that a CMake project finds is the DLL.
  #
  # The tests fuzzer and zstreamtest make -i random cases from the seed -s,
  # which is the time where none is given, so that each build runs the same.
  # fullbench is a benchmark, and -i0 has it run each function for a moment.
  cmakeFlags = [
    "-DBUILD_SHARED_LIBS=ON"
    "-DZSTD_BUILD_TESTS=ON"
    "-DZSTD_FULLBENCH_FLAGS=-i0"
    "-DZSTD_FUZZER_FLAGS=-s1;-i500"
    "-DZSTD_ZSTREAM_FLAGS=-s1;-i500"
  ];

  doCheck = true;
  checkTarget = "test";
  preCheck = ''
    checkFlagsArray+=("ARGS=-E playTests")
  '';
  postCheck = ''
    programs/zstd.exe ../lib/zstd.h -o packed.zst
    programs/zstd.exe -d packed.zst -o unpacked
    cmp unpacked ../lib/zstd.h

    cat > check.c << 'EOF'
    #include <string.h>
    #include "zstd.h"
    int main (void)
    {
      static char text[100000], packed[110000], unpacked[sizeof text];
      size_t length;
      memset (text, 'n', sizeof text);
      length = ZSTD_compress (packed, sizeof packed, text, sizeof text, 3);
      return ZSTD_isError (length)
             || ZSTD_decompress (unpacked, sizeof unpacked, packed, length) != sizeof text
             || memcmp (unpacked, text, sizeof text) != 0;
    }
    EOF
    gcc -I../lib check.c lib/libzstd.dll.a -o lib/check.exe
    lib/check.exe
  '';

  # divsufsort.c begins with a license of its own.
  postInstall = ''
    mkdir -p "$out/share/licenses/zstd"
    sed '/^#/,$d' ../lib/dictBuilder/divsufsort.c > "$out/share/licenses/zstd/LICENSE.divsufsort.c"
  '';

  meta = {
    homepage = "https://facebook.github.io/zstd/";
    description = "Zstandard real-time compression algorithm";
    group = "Libraries";
    mainProgram = "zstd";
  };
}
