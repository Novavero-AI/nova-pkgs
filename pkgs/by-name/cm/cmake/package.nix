# CMake, built from source with its bootstrap script, and the setup hook a
# package that takes it as a build input builds with (setup-hook.sh), as
# nixpkgs' cmake is:
#
#   { stdenv, cmake }:
#   stdenv.mkDerivation { name = "foo"; src = ...; nativeBuildInputs = [ cmake ]; }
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
# no-registry-search.patch has a project's search read nothing from Windows'
# registry, which is the machine's: CMake's own modules look there for a
# Python, a Perl or a NASM that is installed.  Finding Visual Studio still
# reads it.
#
# CMake links the C++ runtime statically on MinGW, so cmake, ctest and cpack
# import Windows' DLLs alone, and the fixup bundles none.
{
  stdenv,
  fetchurl,
}:
let
  version = "4.5.0";
in
stdenv.mkDerivation {
  pname = "cmake";
  inherit version;

  src = fetchurl {
    url = "https://cmake.org/files/v4.5/cmake-${version}.tar.gz";
    sha256 = "424352d6133e8455e020da787008e8dc67abb18820af3532572ab35657e49213";
  };

  patches = [
    ./bootstrap-mingw.patch
    ./no-registry-search.patch
    ./remove-impure-search-paths.patch
  ];

  setupHook = ./setup-hook.sh;

  # bootstrap takes --prefix and --parallel and, after --, the arguments of
  # the cmake it runs; it refuses the --build the stdenv's configure hook
  # gives a configure script, so it is run here.  Tests and the Qt and
  # curses dialogs are not built.
  configurePhase = ''
    runHook preConfigure

    "$SHELL" ./bootstrap \
      "--prefix=$prefix" \
      "--parallel=$NIX_BUILD_CORES" \
      --generator="Unix Makefiles" \
      --no-system-libs \
      --no-qt-gui \
      -- \
      "-DCMAKE_C_COMPILER=$CC" \
      "-DCMAKE_CXX_COMPILER=$CXX" \
      "-DCMAKE_RC_COMPILER=$WINDRES" \
      "-DCMAKE_AR=$AR" \
      "-DCMAKE_RANLIB=$RANLIB" \
      "-DCMAKE_STRIP=$STRIP" \
      "-DCMAKE_MAKE_PROGRAM=$(command -v make)" \
      -DCMAKE_BUILD_TYPE=Release \
      -DBUILD_TESTING=OFF \
      -DBUILD_CursesDialog=OFF \
      -DCMAKE_USE_OPENSSL=OFF

    runHook postConfigure
  '';

  enableParallelBuilding = true;

  # CMake installs the license texts of most of the libraries it bundles in
  # its doc directory.  These are those of the others, and of the code that
  # CMake and the libraries hold from elsewhere, which each file but
  # archive_windows.c begins with.
  postInstall = ''
    licenses=$prefix/share/licenses/cmake
    mkdir -p "$licenses"
    cp Utilities/cmcppdap/LICENSE "$licenses/LICENSE.cmcppdap"
    cp Utilities/cmexpat/COPYING "$licenses/LICENSE.cmexpat"
    cp Utilities/cmjsoncpp/LICENSE "$licenses/LICENSE.cmjsoncpp"
    for file in \
      Source/kwsys/RegularExpression.cxx \
      Utilities/cmcurl/lib/curlx/inet_{ntop,pton}.c \
      Utilities/cmlibarchive/libarchive/archive_{pack_dev,rb,read_support_filter_compress}.c \
      Utilities/cmlibuv/include/uv/tree.h \
      Utilities/cmlibuv/src/{heap-inl.h,idna.c,inet.c} \
      Utilities/cmnghttp2/lib/sfparse.c \
      Utilities/cmzstd/lib/dictBuilder/divsufsort.c; do
      sed '/^#/,$d' "$file" > "$licenses/LICENSE.''${file##*/}"
    done
    sed -n '/^PostgreSQL Database/,/^\*\//p' Utilities/cmlibarchive/libarchive/archive_windows.c \
      > "$licenses/LICENSE.archive_windows.c"
  '';

  meta = {
    homepage = "https://cmake.org/";
    description = "Cross-platform, open-source build system generator";
    group = "Build tools";
    mainProgram = "cmake";
  };
}
