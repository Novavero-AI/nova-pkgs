# libffi, which calls a function whose arguments are known only as the program
# runs, built with its configure script, as libffi-8.dll with its import library
# and as a static library.
#
# Its test suite needs DejaGnu, which is not in the set.  Python's tests of ctypes
# (python3.tests.suite) call through it.
{ stdenv, fetchurl }:
let
  version = "3.8.3";
in
stdenv.mkDerivation {
  pname = "libffi";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libffi/libffi/releases/download/v${version}/libffi-${version}.tar.gz";
    sha256 = "ec4eced49619165c5a18a66b00a0a501250e74eb1b0e7b6547c8beabf95a98e2";
  };

  # libtool works out the way from lib to the directory -bindir names by taking a
  # path apart from its first slash, and does not end with one that begins C:.
  # Without -bindir it puts the DLL in lib/../bin, which is that directory.
  postPatch = ''
    substituteInPlace configure.host --replace-fail ' -bindir "$(bindir)"' ""
  '';

  # libtool takes a MinGW build for one on MSYS, whose paths, /c/..., it has
  # cygpath or cmd respell.  This stdenv's bash spells a path C:/... already,
  # so nothing is to be converted, and these are configure's answers.
  configureFlags = [
    "--enable-static"
    "--disable-docs"
    "--disable-multi-os-directory" # the libraries go in lib, where pkg-config says
    "lt_cv_to_host_file_cmd=func_convert_file_noop"
    "lt_cv_to_tool_file_cmd=func_convert_file_noop"
    "lt_cv_cmd_slashes=one"
  ];
  enableParallelBuilding = true;

  # ld writes the time into the import library, which objcopy -D takes out.
  postInstall = ''
    objcopy -D "$prefix/lib/libffi.dll.a"
  '';

  meta = {
    homepage = "https://sourceware.org/libffi/";
    description = "Portable foreign function interface library";
    group = "Libraries";
  };
}
