# MinGW-w64's headers at v14.0.0, the C library's and the Windows API's
# declarations: mingw-w64-crt-latest and mingw-w64-crt-x86_64 are compiled
# against them, and the compilers after gcc10 are given them, for i686 and
# x86_64 alike.  They are built as mingw-w64-headers is, which says why gcc10
# and the compilers before it have an older release.
#
# _WIN32_WINNT is configure's default, 0xa00, Windows 10.
{
  seedStdenv,
  fetchurl,
}:
let
  pname = "mingw-w64-headers";
  version = "14.0.0";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  src = fetchurl {
    url = "mirror://sourceforge/mingw-w64/mingw-w64-v${version}.tar.bz2";
    hash = "sha256-bq+SHZ65h9OCCzZOqXdbwZuWXsgUkLb91xZSbCjhmVw=";
  };

  preConfigure = "cd mingw-w64-headers";

  # The C library every rung links.  The default is the UCRT.
  configureFlags = [ "--with-default-msvcrt=msvcrt" ];
}
