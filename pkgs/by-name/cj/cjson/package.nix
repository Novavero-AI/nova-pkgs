# cJSON, a JSON parser in C, built with CMake as nixpkgs builds it, as
# libcjson.dll and the static library.
#
# Its CMakeLists.txt takes nixpkgs' two edits: the C standard is C99, which
# the sources use, and the CMake it asks for is 3.10, since CMake 4 refuses a
# project that asks for one before 3.5.
#
# The check phase runs the project's tests.  They are in a directory of
# their own, and Windows looks for a DLL on PATH and not where the program
# was linked with it, so the build directory is on PATH for them.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.7.19";
in
stdenv.mkDerivation {
  pname = "cjson";
  inherit version;

  src = fetchurl {
    url = "https://github.com/DaveGamble/cJSON/archive/refs/tags/v${version}.tar.gz";
    name = "cjson-${version}.tar.gz";
    sha256 = "7fa616e3046edfa7a28a32d5f9eacfd23f92900fe1f8ccd988c1662f30454562";
  };

  postPatch = ''
    substituteInPlace CMakeLists.txt \
      --replace-fail -std=c89 -std=c99 \
      --replace-fail 'cmake_minimum_required(VERSION 3.0)' 'cmake_minimum_required(VERSION 3.10)'
  '';

  nativeBuildInputs = [ cmake ];

  cmakeFlags = [ "-DBUILD_SHARED_AND_STATIC_LIBS=ON" ];

  doCheck = true;
  checkTarget = "test";
  preCheck = ''PATH="$PWD:$PATH"'';

  meta = {
    homepage = "https://github.com/DaveGamble/cJSON";
    description = "Ultralightweight JSON parser in ANSI C";
    group = "Libraries";
  };
}
