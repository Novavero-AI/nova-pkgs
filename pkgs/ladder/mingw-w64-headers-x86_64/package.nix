# mingw-w64-headers-latest's headers for x86_64-w64-mingw32, whose C library
# is the UCRT and not msvcrt.dll: mingw-w64-crt-x86_64 is compiled against
# them, and the x86_64 compilers are given them.
#
# The headers declare the C library their configure is told of, so a compiler
# is given the ones for the library its libmsvcrt.a imports.  The i686 rungs
# link msvcrt.dll, and no program links both: each has its own heap, FILE and
# errno, so what one makes the other cannot take.
{ mingw-w64-headers-latest }:
let
  inherit (builtins.parseDrvName mingw-w64-headers-latest.name) name version;
in
mingw-w64-headers-latest.overrideAttrs (_: {
  name = "${name}-x86_64-w64-mingw32-${version}";
  configureFlags = [ "--with-default-msvcrt=ucrt" ];

  # C99 and C++ programs take printf and scanf from MinGW-w64, as they do with
  # msvcrt.dll: the UCRT's take a long double to be a double, and GCC's is not.
  # stdlib.h goes by the same setting, so strtod and strtof are MinGW-w64's too.
  patches = [ ./long-double-stdio.patch ];
})
