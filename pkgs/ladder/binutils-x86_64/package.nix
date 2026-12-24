# GNU binutils for x86_64-w64-mingw32: the assembler, linker, archiver and
# object tools of the x86_64 cross toolchain, which run on i686 Windows.
# gcc-latest compiles them in the seed stdenv.
#
# Everything before this rung writes i686 code.  The ladder reaches x86_64
# through a cross toolchain, in this order: these tools, gcc-core-x86_64 (a C
# compiler for the runtime), mingw-w64-crt-x86_64 (the runtime) and gcc-x86_64
# (GCC with its libraries).
#
# This is a rung of its own, and not the i686 binutils with --enable-targets,
# because GCC and MinGW-w64's runtime look their tools up under the target's
# name, which only a binutils configured for the target installs.  These tools
# read and write i386 PE too.
#
# binutils gives the reasons for --disable-dependency-tracking,
# --with-lib-path and MAKEINFO.  The libraries are static, bfd's default, so
# the programs import no DLL of binutils'.
{
  seedStdenv,
  fetchurl,
  binutils,
  gcc-latest,
}:
let
  pname = "binutils";
  version = "2.46";
  target = "x86_64-w64-mingw32";
  # The target of the compiler and tools the build runs.
  host = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${target}-${pname}-${version}";
  inherit pname;

  # The archive also holds gold, which configure builds only when asked.
  src = fetchurl {
    url = "mirror://gnu/binutils/binutils-with-gold-${version}.tar.bz2";
    hash = "sha256-uMmj15bcCw6OqTXcJMXI1vNF6xd62lrGpbESLHfWIVg=";
  };

  buildInputs = [
    gcc-latest
    binutils
  ];

  # C_INCLUDE_PATH holds TinyCC's headers, for tcc, and GCC searches it before
  # its own headers.
  preConfigure = ''
    unset C_INCLUDE_PATH
    mkdir ../build
    cd ../build
    configureScript=../binutils-with-gold-${version}/configure
  '';

  configureFlags = [
    "--target=${target}"
    "--enable-64-bit-bfd"
    "--enable-deterministic-archives"
    "--disable-werror"
    # The ladder has no gettext.
    "--disable-nls"
    "--disable-dependency-tracking"
    "--with-lib-path=:"
    # The stdenv's CC, AR and LD are tcc's.
    "CC=${host}-gcc"
    "AR=${host}-ar"
    "LD=${host}-ld"
    # configure's default adds -g, whose debugging information names the build
    # directory.
    "CFLAGS=-O2"
    # Without it ld writes the time of the link into each program.
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  makeFlags = [ "MAKEINFO=true" ];

  enableParallelBuilding = true;
}
