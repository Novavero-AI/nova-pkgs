# MinGW-w64's runtime for i686-w64-mingw32 at mingw-w64-headers-latest's
# release, compiled by gcc10 with binutils in the seed stdenv, for gcc-latest.
# gcc10 has the builtins this release's runtime calls and GCC 4.6.4 lacks.
#
# It is mingw-w64-crt's build, which gives the reasons for the variables unset
# and each flag.  This release has one install rule for each file, so make
# installs in parallel too.
#
# gcc10 has v8.0.3's headers and runtime in its own prefix, and the runtime
# takes in neither: its compiles are given --with-sysroot's headers first, and
# it links no program.
#
# configure links a test program with -nostdlib, to ask whether ld defines
# __ImageBase, as binutils' does.  If that link failed, every object would
# name another symbol and nothing would fail, so
# tests/ladder/mingw-w64-latest.nix pins crt2.o's symbols.
{
  seedStdenv,
  binutils,
  gcc10,
  mingw-w64-headers-latest,
}:
let
  pname = "mingw-w64-crt";
  inherit (builtins.parseDrvName mingw-w64-headers-latest.name) version;
  target = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  inherit (mingw-w64-headers-latest) src;

  buildInputs = [
    gcc10
    binutils
  ];

  preConfigure = ''
    unset CC AR C_INCLUDE_PATH
    mkdir ../build
    cd ../build
    configureScript=../mingw-w64-v${version}/mingw-w64-crt/configure
  '';

  configureFlags = [
    "--host=${target}"
    "--with-sysroot=${mingw-w64-headers-latest}"
    "--with-default-msvcrt=msvcrt"
    "--enable-lib32"
    "--disable-lib64"
    "--disable-dependency-tracking"
    "CFLAGS=-O2"
  ];

  enableParallelBuilding = true;
}
