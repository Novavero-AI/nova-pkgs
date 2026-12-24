# A C++ program built with CMake that finds libgreet-cmake with
# find_package, the CMake counterpart of greeter.  cmake's setup hook puts
# libgreet-cmake on CMAKE_PREFIX_PATH, and the fixup has the program import
# greet.dll by its store path, as the stdenv does for every program that
# imports a dependency's DLL.  With useNinja, ninja's setup hook builds it,
# and greeter-cmake-ninja builds both packages so.
#
#   nova-nix build . -A tests.greeter-cmake
#   .\result\bin\greeter-cmake.exe
{
  stdenv,
  cmake,
  ninja,
  libgreet-cmake,
  useNinja ? false,
}:
stdenv.mkDerivation {
  pname = "greeter-cmake${if useNinja then "-ninja" else ""}";
  version = "1.0";
  src = ./src;
  nativeBuildInputs = [ cmake ] ++ (if useNinja then [ ninja ] else [ ]);
  buildInputs = [ libgreet-cmake ];
}
