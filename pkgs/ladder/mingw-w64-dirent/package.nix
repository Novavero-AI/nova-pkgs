# MinGW-w64's opendir, readdir and closedir as a library for a program
# tinycc-native compiles, with the dirent.h that goes with it.  GCC's cc1 is
# that program: libcpp reads a directory of precompiled headers, and
# msvcrt.dll has no directory stream.  MinGW-w64 has one in libmingwex.a,
# which tcc does not link.
#
# TinyCC's own dirent.h is not the header for this file (include/dirent.h says
# why).  A package that links the library names this output in buildInputs,
# which puts MinGW-w64's header before TinyCC's.
#
# The source is one file of the release mingw-w64-headers unpacks, fetched by
# itself.  It is in the public domain.
{
  fetchurl,
  stage0-pe32,
  tinycc-native,
}:
let
  inherit (stage0-pe32) kaem;

  pname = "mingw-w64-dirent";
  version = "8.0.3";

  # The commit the v8.0.3 tag names.
  rev = "05407e416d4f04dc4a252403160193b735a1c6fd";

  src = fetchurl {
    url = "https://raw.githubusercontent.com/mingw-w64/mingw-w64/${rev}/mingw-w64-crt/misc/dirent.c";
    hash = "sha256-baXryk2yqdTEa1pXRJfPffuhtDfXZEZqn6TIKvw9+wo=";
  };

  cc = "${tinycc-native.compiler}/bin/tcc.exe";
  include = ./include;
in
kaem.runCommand "${pname}-${version}" tinycc-native.env ''
  ${cc} -Wall -I ${include} -c -o dirent.o ${src}
  mkdir -p ''${out}/lib
  mkdir -p ''${out}/include
  ${cc} -ar cr ''${out}/lib/libdirent.a dirent.o
  cp ${include}/dirent.h ''${out}/include/dirent.h
''
// {
  srcs = [ src ];
}
