# A tiny static library built from source, used as an input by
# greeter.  The source is a local directory (not a tarball), which exercises
# unpacking a directory, and a makefile without a configure script.
#
# The makefile's prefix is /usr/local unless given one, so the package
# gives it the output.
{ nuStdenv }:
nuStdenv.mkDerivation {
  name = "libgreet";
  src = ./src;
  installPhase.flags = [ "prefix=$(out)" ];
}
