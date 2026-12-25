# Brotli, Google's compression library and its brotli program, built with
# CMake as nixpkgs builds it: brotli.exe, which imports libbrotlienc.dll and
# libbrotlidec.dll, which both import libbrotlicommon.dll.
#
# The check phase runs the project's tests, which compress and decompress
# files with brotli.exe.  The archive holds fewer test files than the
# repository does, and CMake leaves out the tests of those it lacks.
#
#   nova-nix build . -A brotli
#   .\result\bin\brotli.exe --version
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.2.1";
in
stdenv.mkDerivation {
  pname = "brotli";
  inherit version;

  src = fetchurl {
    url = "https://github.com/google/brotli/archive/refs/tags/v${version}.tar.gz";
    name = "brotli-${version}.tar.gz";
    sha256 = "98d35d11a78dc453aebb7d10c3748f3f73ff78c8267c0dc697b8631f67bf7e8f";
  };

  nativeBuildInputs = [ cmake ];

  doCheck = true;
  checkTarget = "test";

  meta = {
    homepage = "https://github.com/google/brotli";
    description = "General-purpose lossless compression library with CLI";
    group = "Libraries";
    mainProgram = "brotli";
  };
}
