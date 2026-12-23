# pkg-config: pkgconf, a maintained implementation of it, built from source.  In
# a build that has it among its inputs, nuStdenv's or the bash stdenv's by the
# setup hook it installs (setup-hook.sh), it finds the .pc files of the others:
#
#   nuStdenv.mkDerivation { ...; nativeBuildInputs = [ pkg-config ]; buildInputs = [ zlib ]; }
#   stdenv.mkDerivation { ...; nativeBuildInputs = [ pkg-config ]; buildInputs = [ zlib ]; }
#
# The program is installed under both names: cmake's FindPkgConfig and
# autoconf's PKG_PROG_PKG_CONFIG look for pkg-config.
#
# no-registry-search-path.patch has it read no search path from Windows'
# registry, which is the machine's and not the build's inputs'.  pkgconf
# deprecates that itself, and 3.1 is to be without it.
#
# test-runner-no-cmd.patch has the tests' runner start each program
# itself, and not with popen, which starts it through cmd.exe, a program from
# outside the store.
#
# The library is static, so pkgconf.exe imports Windows' DLLs alone.
{ nuStdenv, fetchurl }:
let
  version = "3.0.11";
in
nuStdenv.mkDerivation {
  pname = "pkgconf";
  inherit version;

  src = fetchurl {
    url = "https://distfiles.ariadne.space/pkgconf/pkgconf-${version}.tar.xz";
    sha256 = "d0cd841bc8e55b9da888106c00dc256d05b7d1d8e5a46f4be4eb4c5125bd2dc4";
  };

  patches = [
    ./no-registry-search-path.patch
    ./test-runner-no-cmd.patch
  ];

  # libtool takes a MinGW build for one on MSYS, whose paths, /c/..., it has
  # cygpath or cmd respell.  The stdenv's bash spells a path C:/... already,
  # so nothing is to be converted, and the lt_cv flags are configure's answers.
  #
  # The default personality directory is two separated by ':', which pkgconf for
  # Windows does not split a list at.
  configurePhase.flags = [
    "--disable-shared"
    # Without it the headers declare the library's functions as a DLL's.
    "CPPFLAGS=-DPKGCONFIG_IS_STATIC"
    "lt_cv_to_host_file_cmd=func_convert_file_noop"
    "lt_cv_to_tool_file_cmd=func_convert_file_noop"
    "lt_cv_cmd_slashes=one"
  ];
  preConfigure = ''
    $configureFlags ++= [$"--with-personality-dir=($env.out)/share/pkgconfig/personality.d"]
  '';

  # The makefile's check needs files named pkgconf, test-runner and so on,
  # which are .exe files here.
  doCheck = true;
  preCheck = ''
    for program in ((glob pkgconf.exe) ++ (glob test-*.exe)) {
      touch ($program | str replace --regex '[.]exe$' "")
    }
  '';
  postInstall = ''
    cp ($env.out)/bin/pkgconf.exe ($env.out)/bin/pkg-config.exe
  '';
  setupHook = ./setup-hook.sh;

  meta = {
    homepage = "https://github.com/pkgconf/pkgconf";
    description = "Package compiler and linker metadata toolkit";
    mainProgram = "pkgconf";
  };
}
