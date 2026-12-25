# MinGW-w64's runtime for x86_64-w64-mingw32 at mingw-w64-headers-latest's
# release, compiled by gcc-core-x86_64 with binutils-x86_64 in the seed
# stdenv, for gcc-x86_64 and gcc-native-x86_64.
#
# It is mingw-w64-crt-latest's build for the other target, and for the other
# C library: its libmsvcrt.a, which every link takes, imports the UCRT and not
# msvcrt.dll, as mingw-w64-headers-x86_64's headers declare it.  The UCRT is
# part of Windows 10, and a program imports it under the names of its API
# sets, such as api-ms-win-crt-runtime-l1-1-0.dll.  That recipe and
# mingw-w64-crt give the other reasons.
#
# gcc-core-x86_64 has no runtime of its own, so configure cannot link a whole
# program, which it allows.  Its test of whether ld defines __ImageBase links
# with -nostdlib and needs none.  tests/ladder/mingw-w64-x86_64.nix pins the
# symbols that test decides.
{
  seedStdenv,
  binutils-x86_64,
  gcc-core-x86_64,
  mingw-w64-headers-x86_64,
}:
let
  pname = "mingw-w64-crt";
  inherit (builtins.parseDrvName mingw-w64-headers-x86_64.name) version;
  target = "x86_64-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${target}-${version}";
  inherit pname;

  inherit (mingw-w64-headers-x86_64) src;

  # A DLL's thread-local keys are NULL once their destructors have run, so what
  # runs in the DLL after them, as the C++ library's flush of cout does, reads
  # no memory they freed.
  patches = [ ./tls-key-null.patch ];

  buildInputs = [
    gcc-core-x86_64
    binutils-x86_64
  ];

  preConfigure = ''
    unset CC AR C_INCLUDE_PATH
    mkdir ../build
    cd ../build
    configureScript=../mingw-w64-v${version}/mingw-w64-crt/configure
  '';

  configureFlags = [
    "--host=${target}"
    "--with-sysroot=${mingw-w64-headers-x86_64}"
    "--with-default-msvcrt=ucrt"
    "--disable-lib32"
    "--enable-lib64"
    "--disable-dependency-tracking"
    "CFLAGS=-O2"
  ];

  enableParallelBuilding = true;
}
