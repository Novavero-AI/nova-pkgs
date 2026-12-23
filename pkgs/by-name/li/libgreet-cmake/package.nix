# libgreet as a DLL built with CMake, the CMake counterpart of libgreet, with
# make or, with useNinja, with ninja.  It installs greet.dll, its import library
# and the CMake package files with which greeter-cmake finds it.
{
  nuStdenv,
  cmake,
  ninja,
  useNinja ? false,
}:
nuStdenv.mkDerivation {
  pname = "libgreet-cmake${if useNinja then "-ninja" else ""}";
  version = "1.0";
  src = ./src;
  nativeBuildInputs = [ cmake ] ++ (if useNinja then [ ninja ] else [ ]);
}
