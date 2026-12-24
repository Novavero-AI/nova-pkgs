# A C program that links libgreet, a static library, through buildInputs: the
# stdenv puts libgreet's include directory on CPPFLAGS and its lib directory
# on LDFLAGS.
#
# The makefile's prefix is /usr/local unless given one, and the install phase
# passes make none of its own, so the package gives it the output.
{ stdenv, libgreet }:
stdenv.mkDerivation {
  name = "greeter";
  src = ./src;
  buildInputs = [ libgreet ];
  makeFlags = [ "prefix=$(out)" ];
}
