# GNU hello: a name and a source, with the stdenv's setup.sh doing unpack,
# configure, build and install.  The package set builds it with its stdenv,
# as tests/ladder/stdenv.nix does with substitutes forbidden, and
# tests/ladder/seed-stdenv.nix with the seed stdenv.
#
# `nova-nix build . -A hello` builds it: the root default.nix calls this
# function (it takes { stdenv, fetchurl }) with the set's own packages.
{ stdenv, fetchurl }:
stdenv.mkDerivation {
  name = "hello";
  src = fetchurl {
    url = "mirror://gnu/hello/hello-2.12.3.tar.gz";
    sha256 = "0d5f60154382fee10b114a1c34e785d8b1f492073ae2d3a6f7b147687b366aa0";
  };
}
