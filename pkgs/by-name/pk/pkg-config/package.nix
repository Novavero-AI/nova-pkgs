# pkg-config: pkgconf, a maintained implementation of it, built from source,
# and the setup hook a package that takes it as a build input builds with
# (setup-hook.sh):
#
#   { stdenv, pkg-config, zlib }:
#   stdenv.mkDerivation {
#     name = "foo";
#     src = ...;
#     nativeBuildInputs = [ pkg-config ];
#     buildInputs = [ zlib ];
#   }
#
# The program is installed under both names: cmake's FindPkgConfig and
# autoconf's PKG_PROG_PKG_CONFIG look for pkg-config.
#
# no-registry-search-path.patch has it read no search path from Windows'
# registry, which is the machine's and not the build's inputs'.  pkgconf
# deprecates that itself, and 3.1 is to be without it.
#
# test-runner-no-cmd.patch has the check phase's test runner start each program
# itself, and not with popen, which starts it through cmd.exe, a program from
# outside the store.
#
# The library is static, so pkgconf.exe imports Windows' DLLs alone.
{ stdenv, fetchurl }:
let
  version = "3.0.11";
in
stdenv.mkDerivation {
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

  setupHook = ./setup-hook.sh;

  # libtool takes a MinGW build for one on MSYS, whose paths, /c/..., it has
  # cygpath or cmd respell.  This stdenv's bash spells a path C:/... already,
  # so nothing is to be converted, and these are configure's answers.
  configureFlags = [
    "--disable-shared"
    # Without it the headers declare the library's functions as a DLL's.
    "CPPFLAGS=-DPKGCONFIG_IS_STATIC"
    "lt_cv_to_host_file_cmd=func_convert_file_noop"
    "lt_cv_to_tool_file_cmd=func_convert_file_noop"
    "lt_cv_cmd_slashes=one"
  ];

  # The default is two directories separated by ':', which pkgconf for
  # Windows does not split a list at.
  preConfigure = ''
    configureFlagsArray+=("--with-personality-dir=$prefix/share/pkgconfig/personality.d")
  '';

  enableParallelBuilding = true;

  # The makefile's check needs files named pkgconf, test-runner and so on, which
  # are .exe files here, and the stdenv runs no tests, and says so alone, where
  # make has no rule for one.  Naming the target makes that an error.
  doCheck = true;
  checkTarget = "check";
  preCheck = ''
    for program in pkgconf.exe test-*.exe; do touch "''${program%.exe}"; done
  '';

  # The license texts of the code pkgconf holds from elsewhere, which each file
  # begins with, go beside its own.
  postInstall = ''
    cp "$prefix/bin/pkgconf.exe" "$prefix/bin/pkg-config.exe"
    mkdir -p "$prefix/share/licenses/pkgconf"
    for file in getopt_long.c getopt_long.h spdxtool/serialize.c; do
      sed '/^#/,$d' "cli/$file" > "$prefix/share/licenses/pkgconf/LICENSE.''${file##*/}"
    done
  '';

  meta = {
    homepage = "https://github.com/pkgconf/pkgconf";
    description = "Package compiler and linker metadata toolkit";
    group = "Build tools";
    mainProgram = "pkgconf";
  };
}
