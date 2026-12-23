# Packages of the set as bash builds them, for the checks of the package set's
# stdenv: the set's own are built by nuStdenv.  Each has the source of the set's
# package.
{ pkgs, stdenv }:
let
  build = attrs: stdenv.mkDerivation attrs;
  # The makefile's prefix is /usr/local unless given one.
  make = name: buildInputs: build {
    inherit name buildInputs;
    inherit (pkgs.${name}) src;
    makeFlags = [ "prefix=$(out)" ];
  };
in
rec {
  sed = build {
    name = "sed";
    inherit (pkgs.sed) src;
  };
  zlib = build {
    name = "zlib";
    inherit (pkgs.zlib) src;
    dontConfigure = true;
    buildPhase = ''
      make -f win32/Makefile.gcc AR="$AR" RC="$WINDRES" STRIP="$STRIP"
    '';
    installPhase = ''
      mkdir -p "$prefix/bin" "$prefix/include" "$prefix/lib"
      make install -f win32/Makefile.gcc SHARED_MODE=1 prefix="$prefix" AR="$AR" RC="$WINDRES" STRIP="$STRIP" BINARY_PATH="$prefix/bin" INCLUDE_PATH="$prefix/include" LIBRARY_PATH="$prefix/lib"
    '';
  };
  libgreet = make "libgreet" [ ];
  greeter = make "greeter" [ libgreet ];
  zdemo = make "zdemo" [ zlib ];
}
