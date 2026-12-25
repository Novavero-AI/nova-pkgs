# libpng, the reference library for PNG images, built with CMake as
# libpng16.dll, which imports zlib1.dll, with a static libpng16.a beside its
# import library.
#
# libpng.pc requires zlib, for itself alone (Requires.private), and pkg-config
# looks for what a file requires even so, so a package that takes libpng takes
# zlib with it.
#
# The check phase runs the project's tests.  Windows looks for a DLL on PATH
# and not where a program was linked with it, so the build directory and
# zlib are on PATH for them.
{
  stdenv,
  fetchurl,
  cmake,
  zlib,
}:
let
  version = "1.6.59";
in
stdenv.mkDerivation {
  pname = "libpng";
  inherit version;

  src = fetchurl {
    url = "https://download.sourceforge.net/libpng/libpng-${version}.tar.xz";
    sha256 = "d80dd2a38a37f803cb9b6ac7b14bd6e74ddc3b654780a8380bdf93523fdb4389";
  };

  nativeBuildInputs = [ cmake ];
  propagatedBuildInputs = [ zlib ];

  doCheck = true;
  checkTarget = "test";
  preCheck = ''PATH="$PWD:$PATH"'';

  meta = {
    homepage = "http://www.libpng.org/pub/png/libpng.html";
    description = "Official reference implementation for the PNG file format";
    group = "Libraries";
  };
}
