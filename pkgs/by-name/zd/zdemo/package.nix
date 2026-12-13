# A program that links zlib -- the buildInputs proof on a real third-party
# library.  nova-nix builds zlib first, then builds zdemo with zlib's include/ on
# CPPFLAGS and lib/ on LDFLAGS, so the compiler finds zlib.h and the linker
# resolves -lz against libz.a (static).  zdemo compresses and round-trips a
# string and prints the linked zlib's version.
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
