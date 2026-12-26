# LZ4, a fast compression library and its lz4 program, built with CMake as
# nixpkgs builds it: liblz4.dll, the static library, and lz4.exe, which holds
# the library itself.
# The CMake project is in build/cmake of the source, so the build directory
# is not named build.
#
# cve-2025-62813.patch has LZ4F_createCDict_advanced and LZ4F_getFrameInfo
# refuse a null pointer, for the vulnerability of that number.  The CMake
# project has no tests.
#
#   nova-nix build . -A lz4
#   .\result\bin\lz4.exe --version
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.10.0";
in
stdenv.mkDerivation {
  pname = "lz4";
  inherit version;

  src = fetchurl {
    url = "https://github.com/lz4/lz4/archive/refs/tags/v${version}.tar.gz";
    name = "lz4-${version}.tar.gz";
    sha256 = "537512904744b35e232912055ccf8ec66d768639ff3abe5788d90d792ec5f48b";
  };

  patches = [ ./cve-2025-62813.patch ];

  nativeBuildInputs = [ cmake ];

  cmakeDir = "../build/cmake";
  cmakeBuildDir = "build-dist";

  cmakeFlags = [ "-DBUILD_STATIC_LIBS=ON" ];

  # The top directory's LICENSE names the licenses of lib and of the program,
  # whose texts are beside their sources.  lz4file.c begins with its own.
  postInstall = ''
    mkdir -p "$out/share/licenses/lz4"
    cp ../lib/LICENSE "$out/share/licenses/lz4/LICENSE.lib"
    cp ../programs/COPYING "$out/share/licenses/lz4/COPYING.programs"
    sed '/^#/,$d' ../lib/lz4file.c > "$out/share/licenses/lz4/LICENSE.lz4file.c"
  '';

  meta = {
    homepage = "https://lz4.github.io/lz4/";
    description = "Extremely fast compression algorithm";
    group = "Libraries";
    mainProgram = "lz4";
  };
}
