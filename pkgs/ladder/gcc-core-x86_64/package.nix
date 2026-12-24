# GCC 16.2.0's C compiler and libgcc for x86_64-w64-mingw32, running on i686
# Windows, built by gcc-latest and binutils in the seed stdenv.  It compiles
# MinGW-w64's x86_64 runtime, mingw-w64-crt-x86_64, which gcc-x86_64, the
# compiler with C++, is built against.
#
# The build is gcc-latest's for the other target, and gcc-latest gives the
# reasons.  The compilers and tools it runs are gcc-latest's and binutils'.
# The target's assembler and linker are binutils-x86_64's, and so are its
# other tools, which the build finds on PATH by the target's name.
#
# No runtime exists yet, so make builds all-gcc and all-target-libgcc alone,
# as in gcc-core.
{
  seedStdenv,
  binutils,
  binutils-x86_64,
  gcc-latest,
  mingw-w64-headers-latest,
}:
let
  pname = "gcc-core";
  inherit (builtins.parseDrvName gcc-latest.name) version;
  target = "x86_64-w64-mingw32";
  # The target of the compiler and tools the build runs.
  host = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${target}-${pname}-${version}";
  inherit pname;

  inherit (gcc-latest)
    src
    gmpSrc
    mpfrSrc
    mpcSrc
    preConfigure
    ;

  buildInputs = [
    gcc-latest
    binutils
    binutils-x86_64
  ];

  # gcc-latest gives the reasons for the flag, and for setting this here and
  # not in configureFlags.
  WINDRES = "${host}-windres --use-temp-file";

  configureFlags = [
    "--target=${target}"
    # The same headers serve either target.
    "--with-headers=${mingw-w64-headers-latest}/include"
    "--with-as=${binutils-x86_64}/bin/${target}-as.exe"
    "--with-ld=${binutils-x86_64}/bin/${target}-ld.exe"
    "--with-gnu-as"
    "--with-gnu-ld"
    "--enable-languages=c"
    "--disable-bootstrap"
    "--disable-dependency-tracking"
    "--disable-decimal-float"
    "--disable-lto"
    "--disable-multilib"
    "--disable-nls"
    "--disable-plugin"
    "--disable-shared"
    # A single-threaded libgcc serves a compiler of the runtime alone.
    "--disable-threads"
    "--disable-win32-registry"
    "--without-isl"
    "CC=${host}-gcc"
    "CXX=${host}-g++"
    "AR=${host}-ar"
    "LD=${host}-ld"
    # configure's levels, without the -g it adds.
    "CFLAGS=-O2"
    "CXXFLAGS=-O2"
    "CFLAGS_FOR_TARGET=-O2"
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  enableParallelBuilding = true;
  buildPhase = ''
    sed -e '/TOPLEVEL_CONFIGURE_ARGUMENTS=/d' -i Makefile
    make ''${enableParallelBuilding:+-j$NIX_BUILD_CORES} all-gcc all-target-libgcc
  '';
  # Called by itself, install-strip-gcc takes STRIP from make's command line,
  # which install-strip does not (gcc46-cxx says why, and what -p is for).
  # The rest is as in gcc-latest.
  installPhase = ''
    make ''${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${host}-strip -p' install-strip-gcc install-strip-target-libgcc
    libgccDir=$out/lib/gcc/${target}/${version}
    ${target}-strip -p --strip-debug "$libgccDir"/*.a "$libgccDir"/*.o
    rm -r "$out/libexec/gcc/${target}/${version}/install-tools" "$libgccDir/install-tools"
    rm -r "$out/share/man" "$out/share/info"
    rmdir "$out/share"
  '';
}
// {
  inherit (gcc-latest) srcs;
}
