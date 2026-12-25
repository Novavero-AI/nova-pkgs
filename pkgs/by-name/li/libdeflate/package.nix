# libdeflate, a library for DEFLATE, zlib and gzip data, built with CMake as
# nixpkgs builds it: libdeflate.dll, the static library, and
# libdeflate-gzip.exe and libdeflate-gunzip.exe, which link the static one.
#
# The check phase runs the project's tests, which compare its results with
# zlib's; nothing it installs uses zlib.
#
#   nova-nix build . -A libdeflate
#   .\result\bin\libdeflate-gzip.exe -V
{
  stdenv,
  fetchurl,
  cmake,
  zlib,
}:
let
  version = "1.26";
in
stdenv.mkDerivation {
  pname = "libdeflate";
  inherit version;

  src = fetchurl {
    url = "https://github.com/ebiggers/libdeflate/archive/refs/tags/v${version}.tar.gz";
    name = "libdeflate-${version}.tar.gz";
    sha256 = "bba03fffc5538576213675ce6968fcff6ce2e67d82e4d5febea2d05f9f13cf85";
  };

  nativeBuildInputs = [ cmake ];
  buildInputs = [ zlib ];

  cmakeFlags = [ "-DLIBDEFLATE_BUILD_TESTS=ON" ];

  doCheck = true;
  checkTarget = "test";

  meta = {
    homepage = "https://github.com/ebiggers/libdeflate";
    description = "Fast DEFLATE/zlib/gzip compressor and decompressor";
    group = "Libraries";
    mainProgram = "libdeflate-gzip";
  };
}
