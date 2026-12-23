# A C++ program built with CMake that finds libgreet-cmake with
# find_package, the CMake counterpart of greeter: the configure phase puts
# libgreet-cmake on CMAKE_PREFIX_PATH, and the fixup has the program import
# greet.dll by its store path.  With useNinja, ninja builds it, and
# greeter-cmake-ninja builds both packages so.
#
#   nova-nix build . -A greeter-cmake
#   .\result\bin\greeter-cmake.exe
{
  nuStdenv,
  cmake,
  ninja,
  libgreet-cmake,
  useNinja ? false,
}:
nuStdenv.mkDerivation {
  pname = "greeter-cmake${if useNinja then "-ninja" else ""}";
  version = "1.0";
  src = ./src;
  nativeBuildInputs = [ cmake ] ++ (if useNinja then [ ninja ] else [ ]);
  buildInputs = [ libgreet-cmake ];
}
