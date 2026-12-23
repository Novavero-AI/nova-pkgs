# CMake, built from source with its bootstrap script.  A package that has it
# in nativeBuildInputs is built with it, as with nixpkgs' cmake: one of nuStdenv by
# the phases it provides (providesPhases below), and one of the bash stdenv by the
# setup hook it installs (setup-hook.sh).
#
# bootstrap compiles a cmake of its own with the stdenv's make, and that
# cmake configures the build of the whole of CMake, with the libraries
# CMake bundles: curl, which reaches HTTPS through Windows' Schannel, libuv,
# libarchive and the compression libraries it reads, expat, jsoncpp and
# the others.  bootstrap-mingw.patch has bootstrap take its MinGW path, which
# compiles the Windows sources of KWSys and libuv, on the stdenv's bash:
# bootstrap recognises MinGW by uname, which busybox's names Windows_NT,
# and asks MSYS's bash and cmd for Windows' spelling of a path, which the
# stdenv's bash spells C:/... already.  The generator is Unix Makefiles in
# place of MSYS Makefiles, which names a path /c/..., as only MSYS's
# programs read it.
#
# Both cmakes start the compiler as a process, which the stdenv's gcc and
# g++ are, so CC and CXX name them for both, as they do for every build.
#
# remove-impure-search-paths.patch takes out of Windows' search paths the
# Program Files directories and the current drive's \bin, which no build's
# inputs are in, as nixpkgs' patch of the same name does for Unix's.
#
# CMake links the C++ runtime statically on MinGW, so cmake, ctest and cpack
# import Windows' DLLs alone, and the fixup has none to see to.
{
  nuStdenv,
  fetchurl,
}:
let
  version = "4.5.0";
in
nuStdenv.mkDerivation {
  pname = "cmake";
  inherit version;

  src = fetchurl {
    url = "https://cmake.org/files/v4.5/cmake-${version}.tar.gz";
    sha256 = "424352d6133e8455e020da787008e8dc67abb18820af3532572ab35657e49213";
  };

  patches = [
    ./bootstrap-mingw.patch
    ./remove-impure-search-paths.patch
  ];

  # bootstrap takes --prefix and --parallel and, after --, the arguments of the
  # cmake it runs; it refuses the --build that the configure phase gives a
  # script, so it is run here.  Tests and the Qt and curses dialogs are not
  # built.
  configurePhase = ''
    run-posix $env.SHELL ./bootstrap ...[
      $"--prefix=($env.out)"
      $"--parallel=($env.build.cores)"
      "--generator=Unix Makefiles"
      --no-system-libs
      --no-qt-gui
      --
      $"-DCMAKE_C_COMPILER=($env.CC)"
      $"-DCMAKE_CXX_COMPILER=($env.CXX)"
      $"-DCMAKE_RC_COMPILER=($env.WINDRES)"
      $"-DCMAKE_AR=($env.AR)"
      $"-DCMAKE_RANLIB=($env.RANLIB)"
      $"-DCMAKE_STRIP=($env.STRIP)"
      $"-DCMAKE_MAKE_PROGRAM=($env.build.toolchain.make)"
      -DCMAKE_BUILD_TYPE=Release
      -DBUILD_TESTING=OFF
      -DBUILD_CursesDialog=OFF
      -DCMAKE_USE_OPENSSL=OFF
    ]
  '';
  setupHook = ./setup-hook.sh;

  # The phases of a nuStdenv package that has cmake in nativeBuildInputs.
  passthru.providesPhases = {
    configure = nuStdenv.phases.cmakeConfigure;
    build = nuStdenv.phases.cmakeBuild;
    check = nuStdenv.phases.cmakeCheck;
    install = nuStdenv.phases.cmakeInstall;
  };

  meta = {
    homepage = "https://cmake.org/";
    description = "Cross-platform, open-source build system generator";
    mainProgram = "cmake";
  };
}
