# MinGW-w64's headers at v8.0.3: the C library's and the Windows API's
# declarations for i686-w64-mingw32, which GCC's build reads before any of
# MinGW-w64's runtime exists.  Nothing is compiled: the seed stdenv's sh, make
# and applets copy the files.
#
# v8.0.3 is the newest release whose runtime GCC 4.6.4 compiles.  Later ones
# call builtins it lacks: __atomic_load_n from v9.0.0, and
# __builtin_mul_overflow and __builtin_bswap16 from v13.0.0.
# mingw-w64-headers-latest is the current release, for the compilers after
# gcc10.
#
# configure is given no --host.  It names the widl configure would look for
# under --with-widl and nothing else, and the same files are installed.
{
  seedStdenv,
  fetchurl,
}:
let
  pname = "mingw-w64-headers";
  version = "8.0.3";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  src = fetchurl {
    url = "mirror://sourceforge/mingw-w64/mingw-w64-v${version}.tar.bz2";
    hash = "sha256-1wLvcSyPIgNfgd32CJVCrfa8tupmnU6/TjEfhyQogvA=";
  };

  preConfigure = "cd mingw-w64-headers";

  # The C library every rung links.  It is the default at this release and not
  # at newer ones, whose default is the UCRT.
  configureFlags = [ "--with-default-msvcrt=msvcrt" ];
}
