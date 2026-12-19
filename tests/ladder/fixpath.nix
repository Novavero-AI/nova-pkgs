# A program that Windows loads a DLL for by the DLL's absolute store path,
# with no copy of the DLL beside the program and nothing on PATH: what the
# stdenv's links give every package, as an rpath gives one on ELF.  Each
# derivation built with the stdenv here forbids substitutes, as in
# stdenv.nix, so the three are built on every run.
#
#   library   hello.dll, whose hello() prints "hello from library", and its
#             import library
#   program   hello.exe, which calls hello(), linked by the stdenv's gcc
#             against the import library, with library as a build input
#             and no flag of its own: the stdenv links with ld-fixpath and
#             --fixpath-dll-dir for each dependency's bin directory, so the
#             import names library's bin\hello.dll by its absolute path,
#             and the fixup phase bundles no copy of it
#             (pkgs/stdenv/windows/setup-hooks/fixpath-dll-dirs.sh)
#   run       runs program's hello.exe from a directory without hello.dll,
#             with library on no PATH, and writes what it printed and what
#             program's bin holds, which CI compares with
#             fixpath-answer.txt
#
# The absolute name puts library's store path in hello.exe, so library is
# in program's runtime closure.
let
  pkgs = import ../.. { };

  building = pkgs.stdenv // {
    mkDerivation = attrs: pkgs.stdenv.mkDerivation (attrs // { allowSubstitutes = false; });
  };

  library = building.mkDerivation {
    name = "fixpath-hello-library";
    src = ./fixpath/library;
    dontConfigure = true;
    buildPhase = "gcc -shared -o hello.dll hello.c -Wl,--out-implib,libhello.dll.a";
    installPhase = ''
      mkdir -p "$prefix/bin" "$prefix/lib"
      cp hello.dll "$prefix/bin"
      cp libhello.dll.a "$prefix/lib"
    '';
  };

  program = building.mkDerivation {
    name = "fixpath-hello-program";
    src = ./fixpath/program;
    dontConfigure = true;
    buildInputs = [ library ];
    # LDFLAGS: -L for library's lib, which the stdenv gives makefiles to
    # pass on.
    buildPhase = ''gcc -o hello.exe main.c $LDFLAGS -lhello'';
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp hello.exe "$prefix/bin"
    '';
  };
in
{
  inherit library program;

  run = building.mkDerivation {
    name = "fixpath-hello-run";
    dontUnpack = true;
    dontConfigure = true;
    inherit program;
    buildPhase = ''
      mkdir empty
      cd empty
      # Without the CR the C runtime writes before each line feed.
      "$program/bin/hello.exe" | tr -d '\r' > ../printed.txt
      cd ..
      echo "program's bin holds: $(ls "$program/bin")" >> printed.txt
    '';
    installPhase = ''cp printed.txt "$out"'';
  };
}
