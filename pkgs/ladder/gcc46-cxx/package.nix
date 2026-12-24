# GCC 4.6.4 with C and C++ for i686-w64-mingw32, built by gcc46 and binutils
# in the seed stdenv.  GCC is written in C++ from 4.8 on, so the ladder's next
# GCC, gcc10, needs this one.
#
# The sources are gcc-core's with GCC's g++ archive unpacked over them, and
# the build is gcc-core's: a cross compiler, built beside its source, with the
# paths of binutils' assembler and linker compiled in, and gmp's table written
# from fixed digits.  gcc-core gives the reasons.
#
# libgcc and libstdc++ are static, so a program imports no DLL of GCC's.  The
# thread model is win32 and exceptions are SJLJ, as in gcc-core.
#
# Two builds at the output's own path are the same bytes, but nova-nix build
# --check finds the five drivers, cc1 and cc1plus differ.  It builds at a
# scratch path and rewrites that path's hash in what the builder wrote, and
# each of these also holds a sum of its bytes, which no rewrite reaches: the
# PE checksum, and in cc1 and cc1plus an MD5 of the objects they link.
{
  seedStdenv,
  fetchurl,
  binutils,
  gcc-core,
  gcc46,
  mingw-w64-crt,
  mingw-w64-headers,
}:
let
  pname = "gcc-cxx";
  inherit (builtins.parseDrvName gcc-core.name) version;

  cxxSrc = fetchurl {
    url = "mirror://gnu/gcc/gcc-${version}/gcc-g++-${version}.tar.gz";
    hash = "sha256-aQpdT2ZBgGQNsoB540YUaBksSEw31vZx3eS1On+ZGLs=";
  };

  target = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  inherit (gcc-core)
    src
    gmpSrc
    gmpPatch
    mpfrSrc
    mpcSrc
    ;
  inherit cxxSrc;

  buildInputs = [
    gcc46
    binutils
  ];

  # C_INCLUDE_PATH holds TinyCC's headers, for tcc, and GCC searches it before
  # its own headers and MinGW-w64's.
  preConfigure = ''
    tar xf "$cxxSrc" -C ..
    tar xf "$gmpSrc"
    mv gmp-${gcc-core.gmpVersion} gmp
    (cd gmp && patch -p1 -i "$gmpPatch")
    tar xf "$mpfrSrc"
    mv mpfr-${gcc-core.mpfrVersion} mpfr
    tar xf "$mpcSrc"
    mv mpc-${gcc-core.mpcVersion} mpc
    unset C_INCLUDE_PATH
    mkdir ../build
    cd ../build
    configureScript=../gcc-${version}/configure
  '';

  configureFlags = [
    "--target=${target}"
    "--with-headers=${mingw-w64-headers}/include"
    # GCC copies the runtime into its output too, as i686-w64-mingw32/lib.
    # libstdc++'s configure links its tests against it, and the installed
    # driver finds it there with no flag.
    "--with-libs=${mingw-w64-crt}/lib"
    "--with-as=${binutils}/bin/${target}-as.exe"
    "--with-ld=${binutils}/bin/${target}-ld.exe"
    "--enable-languages=c,c++"
    "--enable-checking=release"
    "--disable-bootstrap"
    "--disable-dependency-tracking"
    "--disable-libgomp"
    "--disable-libmudflap"
    "--disable-libquadmath"
    "--disable-libssp"
    "--disable-libstdcxx-pch"
    "--disable-lto"
    "--disable-multilib"
    # The messages stay in English, which is all a build needs.
    "--disable-nls"
    "--disable-shared"
    "--disable-win32-registry"
    # gcc46's and binutils' programs are on PATH under the target's name
    # alone, and the stdenv's CC, AR and LD are tcc's.
    "CC=${target}-gcc"
    "AR=${target}-ar"
    "LD=${target}-ld"
    # The levels nixpkgs builds this compiler with.  The target libraries'
    # flags are given so that configure adds no -g to them (gcc-core says
    # why).
    "CFLAGS=-O1"
    "CXXFLAGS=-O1"
    "CFLAGS_FOR_TARGET=-O0"
    "CXXFLAGS_FOR_TARGET=-O0"
    # ld writes the time of the link into a PE image unless it is given this,
    # which GCC never passes, and the seed stdenv has no compiler wrapper to
    # add it.  It replaces the stdenv's LDFLAGS, so no -L of a build input
    # reaches a link.
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  makeFlags = [ "LIBGCC2_DEBUG_CFLAGS=-g0" ];

  enableParallelBuilding = true;
  # -p keeps the zero time stamp ld wrote.  But this STRIP does not run:
  # install-strip's own makes take no variable from make's command line, so
  # they run the one configure records.  That is the command true, since PATH
  # has no program named strip, and the programs keep their symbols.
  # gcc-native-x86_64 has STRIP in the environment, where configure takes it.
  installPhase = "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} $makeFlags 'STRIP=${target}-strip -p' install-strip";
}
// {
  srcs = gcc-core.srcs ++ [ cxxSrc ];
}
