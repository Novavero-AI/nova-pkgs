# pugixml, an XML parser in C++ with XPath, built with CMake as nixpkgs
# builds it: a static library, with long long support, which nixpkgs turns on
# in pugiconfig.hpp for the programs that use it.
#
# The check phase runs the project's tests.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.16";
in
stdenv.mkDerivation {
  pname = "pugixml";
  inherit version;

  src = fetchurl {
    url = "https://github.com/zeux/pugixml/archive/refs/tags/v${version}.tar.gz";
    name = "pugixml-${version}.tar.gz";
    sha256 = "357bcab8877dc9943f355d3a72daba1b053238ba955f50fa81586afb65090219";
  };

  postPatch = ''
    substituteInPlace src/pugiconfig.hpp \
      --replace-fail '// #define PUGIXML_HAS_LONG_LONG' '#define PUGIXML_HAS_LONG_LONG'
  '';

  nativeBuildInputs = [ cmake ];

  cmakeFlags = [ "-DPUGIXML_BUILD_TESTS=ON" ];

  doCheck = true;
  checkTarget = "test";

  meta = {
    homepage = "https://pugixml.org/";
    description = "Light-weight, simple and fast XML parser for C++ with XPath support";
    group = "Libraries";
  };
}
