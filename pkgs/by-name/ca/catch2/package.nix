# Catch2, a test framework for C++, built with CMake as nixpkgs builds it: the
# static libCatch2.a, and libCatch2Main.a, which holds a main that runs the
# tests of the program that links it.
#
# Its own tests need Python, which is not in the set, so they are not built.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "3.16.1";
in
stdenv.mkDerivation {
  pname = "catch2";
  inherit version;

  src = fetchurl {
    url = "https://github.com/catchorg/Catch2/archive/refs/tags/v${version}.tar.gz";
    name = "catch2-${version}.tar.gz";
    sha256 = "d16bd1b8b2364918bd472cb216394acb93bde6784890df0d91bccfb3f28d777d";
  };

  nativeBuildInputs = [ cmake ];

  # The .pc files put the prefix before each of these, which cmake's setup
  # hook gives as absolute paths.
  cmakeFlags = [
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DCMAKE_INSTALL_LIBDIR=lib"
  ];

  meta = {
    homepage = "https://github.com/catchorg/Catch2";
    description = "Modern, C++-native, test framework for unit-tests";
    group = "Libraries";
  };
}
