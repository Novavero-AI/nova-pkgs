# The bash stdenv and nuStdenv using each other's packages:
#
#   library  built by the stdenv: multiply.dll, its header and import library
#   program  built by nuStdenv, linked with library
#   check    built by the stdenv: runs program and compares what it prints
#            with a string
#
# wrong is check with another string, which fails.
let
  pkgs = import ../../.. { };
  inherit (pkgs) stdenv nuStdenv;
in
rec {
  library = stdenv.mkDerivation {
    name = "multiply";
    src = ./library;
    buildPhase = ''
      gcc -shared multiply.c -o multiply.dll -Wl,--out-implib,libmultiply.dll.a
    '';
    installPhase = ''
      mkdir -p "$out/bin" "$out/include" "$out/lib"
      cp multiply.dll "$out/bin"
      cp multiply.h "$out/include"
      cp libmultiply.dll.a "$out/lib"
    '';
  };

  program = nuStdenv.mkDerivation {
    name = "multiply-program";
    src = ./program;
    buildInputs = [ library ];
    buildPhase = ''
      let include = $env.build.includeDirs | each {|dir| $"-I($dir)" }
      let lib = $env.build.libDirs | each {|dir| $"-L($dir)" }
      ^$env.build.toolchain.cc ...$include main.c ...$lib -lmultiply -o multiply.exe
    '';
    installPhase = ''
      mkdir ($env.out)/bin
      cp multiply.exe ($env.out)/bin
    '';
  };

  check = stdenv.mkDerivation {
    name = "multiply-check";
    buildInputs = [ program ];
    expected = "6 * 7 = 42";
    dontUnpack = true;
    buildPhase = ''
      actual=$(multiply.exe | tr -d '\r')
      if [[ $actual != "$expected" ]]; then
        echo "multiply.exe printed '$actual', not '$expected'" >&2
        exit 1
      fi
      echo "multiply.exe printed '$actual', as expected"
    '';
    installPhase = ''
      echo "$actual" > "$out"
    '';
  };

  wrong = check.overrideAttrs { expected = "6 * 7 = 41"; };
}
