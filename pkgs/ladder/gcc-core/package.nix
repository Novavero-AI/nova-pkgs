# GCC 4.6.4's C compiler and libgcc for i686-w64-mingw32, the ladder's first
# GCC.  tinycc-native compiles the compiler in the seed stdenv, and that
# compiler compiles libgcc in the same make.  It compiles MinGW-w64's runtime,
# mingw-w64-crt, and gcc46 lays the two out in one prefix, where the driver
# links a program.
#
# The stdenv's triple, i686-pc-mingw32, is the build and the host, and the
# target is binutils', so GCC takes itself for a cross compiler.  That is what
# it is: tcc reads TinyCC's headers and links msvcrt.dll, and GCC's target has
# MinGW-w64's headers and runtime.  So the programs install as
# bin/i686-w64-mingw32-<name>.exe, and GCC never compiles itself a second
# time.
#
# No runtime exists yet, so make builds all-gcc and all-target-libgcc alone.
# A static libgcc links nothing and needs only MinGW-w64's headers.
#
# The thread model is win32 and exceptions are SJLJ, the defaults of this
# release for a 32-bit MinGW target.
#
# The programs import msvcrt.dll, kernel32.dll and user32.dll alone, and
# nothing msvcrt.dll gained after Windows XP.
{
  seedStdenv,
  fetchurl,
  binutils,
  mingw-w64-dirent,
  mingw-w64-headers,
}:
let
  pname = "gcc-core";
  version = "4.6.4";
  gmpVersion = "4.3.2";
  mpfrVersion = "2.4.2";
  mpcVersion = "1.0.3";

  src = fetchurl {
    url = "mirror://gnu/gcc/gcc-${version}/gcc-core-${version}.tar.gz";
    hash = "sha256-5TSlywWrg51897JJb9XfQudjUpJsHPDZTedhhMJqc5w=";
  };
  gmpSrc = fetchurl {
    url = "mirror://gnu/gmp/gmp-${gmpVersion}.tar.gz";
    hash = "sha256-e+OtFkG5mxf2qL5ql28flU6ZfEHpGa1+DEGP6EjBPJc=";
  };
  mpfrSrc = fetchurl {
    url = "mirror://gnu/mpfr/mpfr-${mpfrVersion}.tar.gz";
    hash = "sha256-JG1+GEBIsfxI02lt0wLJd04k6SEgQiFUB0XlRkAitjc=";
  };
  mpcSrc = fetchurl {
    url = "mirror://gnu/mpc/mpc-${mpcVersion}.tar.gz";
    hash = "sha256-YX3sxuoJiJ+wjt4zCRegCxaAm424jCnDG/u0nL+I7MM=";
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

  # The edit binutils' patch of this name makes, to GCC's copy of the header.
  # Without it the driver calls the Windows API as cdecl each time it runs a
  # program (binutils says why).
  patches = [ ./fix-tinycc-attribute.patch ];
  # gmp writes a table of each base's digits per bit with a program it runs at
  # build time, which takes the last digit from the machine's log and printf.
  # The x86 emulator of ARM64 Windows gives some bases another last digit than
  # x64 does, so the two would build different compilers.  The patch has the
  # program write fixed digits.
  gmpPatch = ./gmp-bases-digits.patch;

  buildInputs = [
    mingw-w64-dirent
    binutils
  ];

  # gmp, mpfr and mpc are built in GCC's tree, which finds each in a directory
  # of its own name.  libtool archives libgmp.a in one command of some 7,400
  # characters.  Past 8,192 it would add the objects in steps, which tcc -ar
  # cannot do, since it writes an archive anew each time.
  #
  # The build directory is beside the source.  In the source, gcc's Makefile
  # names the build machine's fixincl by two paths that differ, neither of
  # them a file, since the program is fixincl.exe, and make then links
  # fixincl.o alone.
  #
  # C_INCLUDE_PATH stays set, for tcc.  libgcc's compiles are given GCC's and
  # MinGW-w64's headers with -B and -isystem, which GCC searches first.
  preConfigure = ''
    tar xf "$gmpSrc"
    mv gmp-${gmpVersion} gmp
    (cd gmp && patch -p1 -i "$gmpPatch")
    tar xf "$mpfrSrc"
    mv mpfr-${mpfrVersion} mpfr
    tar xf "$mpcSrc"
    mv mpc-${mpcVersion} mpc
    mkdir ../build
    cd ../build
    configureScript=../gcc-${version}/configure
  '';

  configureFlags = [
    "--target=${target}"
    # GCC copies these into its output, as i686-w64-mingw32/sys-include.
    # --with-sysroot, which would name them where they are, reaches mpc's
    # configure too, which refuses a path that does not begin with '/', and a
    # store path on Windows begins with a drive letter.
    "--with-headers=${mingw-w64-headers}/include"
    # A cross GCC looks for as and ld in its own prefix and then on PATH.
    # binutils is another output, so their paths are compiled into the driver.
    "--with-as=${binutils}/bin/${target}-as.exe"
    "--with-ld=${binutils}/bin/${target}-ld.exe"
    "--enable-languages=c"
    "--disable-shared"
    "--disable-multilib"
    "--disable-lto"
    "--disable-plugin"
    "--disable-decimal-float"
    # As in binutils, for libintl's declaration of alloca.
    "--disable-nls"
    # A GCC on Windows takes its directories from the registry wherever its
    # configure can link advapi32.
    "--disable-win32-registry"
    "--disable-dependency-tracking"
    # libcpp reads a directory of precompiled headers with opendir, which
    # msvcrt.dll lacks and mingw-w64-dirent supplies.  This flag puts the
    # library after libcpp on each link line.  The stdenv splits
    # configureFlags at spaces, so it holds one library, and LDFLAGS the
    # other: libiberty calls CharLowerBuff, in user32.dll, which tcc does not
    # link by itself.
    "--with-stage1-libs=${mingw-w64-dirent}/lib/libdirent.a"
    "LDFLAGS=-luser32"
    # libiberty, gmp and mpfr each declare alloca as returning char * unless
    # it is a macro, which tcc, declaring it itself, rejects.  A macro that
    # names itself leaves their calls to tcc's.
    "CFLAGS=-Dalloca=alloca"
    # libgcc's flags.  The default adds -g, whose debugging information would
    # name the build directory and the store paths the compiler read.
    "CFLAGS_FOR_TARGET=-O2"
  ];

  # gcc's Makefile gives libgcc -g through this variable as well.  The top
  # level passes it on only when it is not empty, so it is -g0.
  makeFlags = [ "LIBGCC2_DEBUG_CFLAGS=-g0" ];

  enableParallelBuilding = true;
  buildPhase = "make \${enableParallelBuilding:+-j$NIX_BUILD_CORES} $makeFlags all-gcc all-target-libgcc";
  installPhase = "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} $makeFlags install-gcc install-target-libgcc";
}
// {
  srcs = [
    src
    gmpSrc
    mpfrSrc
    mpcSrc
  ];
  # The directories gmpSrc, mpfrSrc and mpcSrc unpack to are named for
  # these, and gcc46-cxx unpacks the same archives.
  inherit gmpVersion mpfrVersion mpcVersion;
}
