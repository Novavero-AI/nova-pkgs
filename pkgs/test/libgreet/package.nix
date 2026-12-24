# A tiny static library built from source, used as a buildInputs dependency by
# greeter.  The source is a local directory (not a tarball), which exercises
# the stdenv's directory-source path and its "no ./configure, just make" path.
#
# The makefile's prefix is /usr/local unless given one, and the install phase
# passes make none of its own, so the package gives it the output.
{ stdenv }:
stdenv.mkDerivation {
  name = "libgreet";
  src = ./src;
  makeFlags = [ "prefix=$(out)" ];
}
