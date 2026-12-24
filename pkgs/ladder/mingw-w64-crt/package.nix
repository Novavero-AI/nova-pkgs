# MinGW-w64's runtime for i686-w64-mingw32 at mingw-w64-headers' release,
# compiled by gcc-core with binutils in the seed stdenv: crt2.o and the other
# startup objects, libmingw32.a, libmingwex.a, libmoldname.a, libm.a, and an
# import library for each DLL, libmsvcrt.a and libkernel32.a among them.
# gcc46 lays it out in the compiler's prefix, and gcc46-cxx and gcc10 take it
# as their target's runtime.
#
# configure links one test program, to ask whether ld defines __CTOR_LIST__,
# as binutils' does.  If that link failed, crt2.o would define the symbol
# itself and nothing would fail, so tests/ladder/gcc46.nix pins crt2.o's
# symbols.
{
  seedStdenv,
  binutils,
  gcc-core,
  mingw-w64-headers,
}:
let
  pname = "mingw-w64-crt";
  version = "8.0.3";
  target = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  inherit (mingw-w64-headers) src;

  buildInputs = [
    gcc-core
    binutils
  ];

  # configure looks its tools up under the host's name, on PATH, unless CC and
  # AR name others, and the stdenv's are tcc's.  C_INCLUDE_PATH holds TinyCC's
  # headers, for tcc, and GCC searches it before MinGW-w64's.  With either
  # set, configure stops at its check for a MinGW-w64 header.
  preConfigure = ''
    unset CC AR C_INCLUDE_PATH
    mkdir ../build
    cd ../build
    configureScript=../mingw-w64-v${version}/mingw-w64-crt/configure
  '';

  configureFlags = [
    "--host=${target}"
    # Whose include directory the runtime is compiled against.
    "--with-sysroot=${mingw-w64-headers}"
    # The C library libmsvcrt.a imports, which has to be the one the headers
    # are for.  Newer releases default to the UCRT.
    "--with-default-msvcrt=msvcrt"
    # Left to itself, configure decides on each by compiling a test, and a
    # compiler that fails it would leave a runtime with no libraries and a
    # build that passes.
    "--enable-lib32"
    "--disable-lib64"
    "--disable-dependency-tracking"
    # configure's default adds -g, whose debugging information would name the
    # build directory and the store paths the compiler read, in every object.
    "CFLAGS=-O2"
  ];

  enableParallelBuilding = true;
  # Two rules install lib32/libntoskrnl.a, and make -j runs them at once on
  # the one file.
  enableParallelInstalling = false;
}
