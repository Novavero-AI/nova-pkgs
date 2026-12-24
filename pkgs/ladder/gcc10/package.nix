# GCC 10.4.0 with C and C++ for i686-w64-mingw32, built by gcc46-cxx and
# binutils in the seed stdenv.  It is the newest release GCC 4.6 builds:
# 10.5.0 fails to build with it, and GCC 11 needs a C++11 compiler.  It
# compiles gcc-latest and the newest MinGW-w64 runtime, mingw-w64-crt-latest.
#
# It links the runtime GCC 4.6.4 compiled, MinGW-w64 v8.0.3's
# (mingw-w64-headers says why that release).
#
# The build is gcc46-cxx's: a cross compiler, built beside its source, with
# gmp, mpfr and mpc in its tree, the paths of binutils' assembler and linker
# compiled in, and MinGW-w64's headers and runtime copied into its output.
# libgcc and libstdc++ are static, the thread model is win32 and exceptions
# are SJLJ, as there.  gcc46-cxx and gcc-core give the reasons.
{
  seedStdenv,
  fetchurl,
  binutils,
  gcc46-cxx,
  mingw-w64-crt,
  mingw-w64-headers,
}:
let
  pname = "gcc";
  version = "10.4.0";
  # The last GMP that compiles with GCC 4.6.
  gmpVersion = "6.2.1";
  mpfrVersion = "4.2.2";
  mpcVersion = "1.4.1";

  src = fetchurl {
    url = "mirror://gnu/gcc/gcc-${version}/gcc-${version}.tar.xz";
    hash = "sha256-ySl9W818tD89/C/tU4npSMkxL9li72pM5FXP+WPr5PE=";
  };
  gmpSrc = fetchurl {
    url = "mirror://gnu/gmp/gmp-${gmpVersion}.tar.xz";
    hash = "sha256-/UgpkSzd0S+EGBw0Ucx1K+IkZD6H+sSXtp7d2txJtPI=";
  };
  mpfrSrc = fetchurl {
    url = "mirror://gnu/mpfr/mpfr-${mpfrVersion}.tar.xz";
    hash = "sha256-tnugOD736KhWNzTi6InvXsPDuJigHQD6CmhprYHGzgE=";
  };
  mpcSrc = fetchurl {
    url = "mirror://gnu/mpc/mpc-${mpcVersion}.tar.xz";
    hash = "sha256-kSBM0y8WS9O3yZLUpqjOZRlRGq2rMPeLaYLQv41z6TE=";
  };

  target = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  inherit
    src
    gmpSrc
    mpfrSrc
    mpcSrc
    ;

  # GCC builds libcpp for the build machine as well, and libcpp's Makefile
  # names ar and not the AR configure was given.  The ar on PATH is busybox's
  # applet, which takes no u modifier and makes no libcpp.a.  With the patch
  # libcpp's configure takes the AR it is given, as it does from GCC 11 on.
  patches = [ ./libcpp-configure-ar.patch ];

  buildInputs = [
    gcc46-cxx
    binutils
  ];

  preConfigure = ''
    tar xf "$gmpSrc"
    mv gmp-${gmpVersion} gmp
    tar xf "$mpfrSrc"
    mv mpfr-${mpfrVersion} mpfr
    tar xf "$mpcSrc"
    mv mpc-${mpcVersion} mpc
    unset C_INCLUDE_PATH
    mkdir ../build
    cd ../build
    configureScript=../gcc-${version}/configure
  '';

  configureFlags = [
    "--target=${target}"
    "--with-headers=${mingw-w64-headers}/include"
    "--with-libs=${mingw-w64-crt}/lib"
    "--with-as=${binutils}/bin/${target}-as.exe"
    "--with-ld=${binutils}/bin/${target}-ld.exe"
    "--enable-languages=c,c++"
    "--enable-checking=release"
    "--disable-serial-configure"
    "--disable-analyzer"
    "--disable-bootstrap"
    "--disable-dependency-tracking"
    "--disable-decimal-float"
    "--disable-libsanitizer"
    "--disable-libssp"
    "--disable-libgomp"
    "--disable-libquadmath"
    "--disable-libitm"
    "--disable-libvtv"
    "--disable-libatomic"
    "--disable-libstdcxx-pch"
    "--disable-lto"
    "--disable-multilib"
    "--disable-nls"
    "--disable-plugin"
    "--without-isl"
    "--disable-libstdcxx-filesystem-ts"
    "--disable-shared"
    "--disable-win32-registry"
    # CXX too, since GCC 10 is written in C++.
    "CC=${target}-gcc"
    "CXX=${target}-g++"
    "AR=${target}-ar"
    "LD=${target}-ld"
    # The levels nixpkgs builds this compiler with, but for libgcc's.
    "CFLAGS=-O1"
    "CXXFLAGS=-O1"
    # libgcc's, which it takes after its own -O2.  At -O0 its 64-bit division
    # functions register with the SJLJ unwinder.  MinGW-w64's printf calls
    # them, so every C program would take in the unwinder after the libraries
    # it needs, and none would link.
    "CFLAGS_FOR_TARGET=-O2"
    "CXXFLAGS_FOR_TARGET=-O0"
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  enableParallelBuilding = true;
  # libgcc's own Makefile adds -g, which no variable the top level passes on
  # reaches.  Its debugging information names the build directory, in every
  # program that links these three files, so strip removes it.  It keeps an
  # archive's symbol index, so they need no ranlib.  The programs keep their
  # symbols, since install-strip does not see STRIP (gcc46-cxx says why).
  installPhase = ''
    make ''${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${target}-strip -p' install-strip
    libgccDir=$out/lib/gcc/${target}/${version}
    ${target}-strip -p --strip-debug "$libgccDir/libgcc.a" "$libgccDir/libgcov.a" "$libgccDir/crtfastmath.o"
  '';
}
// {
  srcs = [
    src
    gmpSrc
    mpfrSrc
    mpcSrc
  ];
}
