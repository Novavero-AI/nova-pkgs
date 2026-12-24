# A C program that links zlib through buildInputs: the stdenv puts zlib's
# include directory on CPPFLAGS and its lib directory on LDFLAGS.  -lz takes
# zlib's import library, so the program imports zlib's DLL, by its store path.
# It compresses a string, decompresses it again and prints the version of the
# zlib it runs with.
#
# The makefile's prefix is /usr/local unless given one, and the install phase
# passes make none of its own, so the package gives it the output.
{ stdenv, zlib }:
stdenv.mkDerivation {
  name = "zdemo";
  src = ./src;
  buildInputs = [ zlib ];
  makeFlags = [ "prefix=$(out)" ];
}
