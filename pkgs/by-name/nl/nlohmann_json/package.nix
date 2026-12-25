# JSON for Modern C++, a library of headers alone, which CMake installs with
# the CMake package and the .pc file that name them.
#
# The release's json.tar.xz is the headers and their CMakeLists.txt, without
# the tests, whose data is an archive of its own.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "3.12.0";
in
stdenv.mkDerivation {
  pname = "nlohmann_json";
  inherit version;

  src = fetchurl {
    url = "https://github.com/nlohmann/json/releases/download/v${version}/json.tar.xz";
    name = "nlohmann_json-${version}.tar.xz";
    sha256 = "42f6e95cad6ec532fd372391373363b62a14af6d771056dbfc86160e6dfff7aa";
  };

  nativeBuildInputs = [ cmake ];

  # nlohmann_json.pc puts the prefix before the include directory, which
  # cmake's setup hook gives as an absolute path.
  cmakeFlags = [
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DJSON_BuildTests=OFF"
  ];

  meta = {
    homepage = "https://json.nlohmann.me";
    description = "JSON for Modern C++";
    group = "Libraries";
  };
}
