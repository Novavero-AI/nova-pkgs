# libgreet as a DLL built with CMake through cmake's setup hook, the CMake
# counterpart of libgreet: the hook configures in a build directory with the
# stdenv's toolchain, and the stdenv's build and install phases run make
# there, or, with useNinja, ninja's setup hook runs ninja.  It installs
# greet.dll, its import library and the CMake package files with which
# greeter-cmake finds it.
{
  stdenv,
  cmake,
  ninja,
  useNinja ? false,
}:
stdenv.mkDerivation {
  pname = "libgreet-cmake${if useNinja then "-ninja" else ""}";
  version = "1.0";
  src = ./src;
  nativeBuildInputs = [ cmake ] ++ (if useNinja then [ ninja ] else [ ]);
}
