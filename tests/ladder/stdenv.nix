# The package set's stdenv, as the Stdenv (Windows) CI jobs build it.  Each
# check forbids substitutes, as the checks kaem builds do (see check.nix),
# so the stdenv builds it on every run.
#
# hello, gnused and zlib are the package set's own, and libgreet and greeter,
# which links it, its test programs, each called with that stdenv.  flags has
# the stdenv's commands build the programs of stdenv-flags and writes what
# flags.sh there says, which CI compares with stdenv-flags-answer.txt.  names
# gives the stdenv's tools file names and arguments that are not ASCII.  prng
# installs a program that imports bcryptprimitives.dll, which Windows provides
# and no input does, and graphics one that imports the DLLs a game uses.
# phases is a C program with a configure script and a makefile, which runs
# through nixpkgs' setup.sh's unpack, patch, configure, build, check, install
# and fixup phases, each recording that it ran in nix-support/phases, which CI
# compares with stdenv-phases-answer.txt, with the lines the program prints.
let
  pkgs = import ../.. { };

  building = pkgs.stdenv // {
    mkDerivation = attrs: pkgs.stdenv.mkDerivation (attrs // { allowSubstitutes = false; });
  };

  # A package of the set called with the stdenv, and with what else it
  # takes from the builds here.
  withStdenv = path: args: pkgs.lib.callPackageWith pkgs (../../pkgs + path) ({ stdenv = building; } // args);

  libgreet = withStdenv "/test/libgreet/package.nix" { };

  # A command for a phase's hook to run: it appends the phase's name to a
  # file beside the source tree, which a phase that ran to its end, and each
  # phase before it, has written.
  record = phase: ''echo ${phase} >> "$NIX_BUILD_TOP/phases"'';
in
{
  hello = withStdenv "/by-name/he/hello/package.nix" { };
  gnused = withStdenv "/by-name/gn/gnused/package.nix" { };
  zlib = withStdenv "/by-name/zl/zlib/package.nix" { };
  inherit libgreet;
  greeter = withStdenv "/test/greeter/package.nix" { inherit libgreet; };

  flags = building.mkDerivation {
    name = "stdenv-flags";
    src = ./stdenv-flags;
    dontConfigure = true;
    # The drivers the stdenv's wrap, which flags.sh runs by their paths to
    # see what the wrappers keep from them.
    compilers = "${pkgs.gcc-native-x86_64}/bin";
    buildPhase = "bash ./flags.sh";
    installPhase = ''cp flags.txt "$out"'';
  };

  # makeBinaryWrapper's wrappers, which check.sh there makes and runs; a check
  # that fails fails the build.
  wrappers = building.mkDerivation {
    name = "stdenv-wrappers";
    src = ./stdenv-wrappers;
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    dontConfigure = true;
    buildPhase = "source ./check.sh 2>&1 | tee checks.txt; (( PIPESTATUS[0] == 0 ))";
    installPhase = ''cp checks.txt "$out"'';
  };

  # The stdenv's tools with file names and arguments that are not ASCII, which
  # check.sh there compares with what Windows holds, and with a long path; a
  # check that fails fails the build.
  names = building.mkDerivation {
    name = "stdenv-names";
    src = ./stdenv-names;
    dontConfigure = true;
    buildPhase = "source ./check.sh 2>&1 | tee checks.txt; (( PIPESTATUS[0] == 0 ))";
    installPhase = ''cp checks.txt "$out"'';
  };

  # The fixup phase fails a build whose program imports a DLL that is
  # neither a system one nor in a declared input, so this builds only
  # while bcryptprimitives.dll counts as Windows' own.
  prng = building.mkDerivation {
    name = "stdenv-prng";
    src = ./stdenv-prng;
    dontConfigure = true;
    buildPhase = "gcc -o prng.exe prng.c -lbcryptprimitives";
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp prng.exe "$prefix/bin"
    '';
  };

  # The same for the DLLs of Windows a game draws, plays and reads its
  # controls with.
  graphics = building.mkDerivation {
    name = "stdenv-graphics";
    src = ./stdenv-graphics;
    dontConfigure = true;
    buildPhase = "gcc -o graphics.exe graphics.c -lopengl32 -lglu32 -ld3d9 -ld3d11 -ldxgi -ldinput8 -ldsound -lxinput1_4";
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp graphics.exe "$prefix/bin"
    '';
  };

  phases = building.mkDerivation {
    name = "stdenv-phases";
    src = ./stdenv-phases;
    doCheck = true;
    # A backslash the package means, which the stdenv leaves in place.
    configureFlags = [ "--program-prefix=a\\b" ];
    postUnpack = record "unpackPhase";
    postPatch = record "patchPhase";
    postConfigure = record "configurePhase";
    postBuild = record "buildPhase";
    postCheck = record "checkPhase";
    postInstall = record "installPhase";
    postFixup = ''
      ${record "fixupPhase"}
      mkdir -p "$out/nix-support"
      cp "$NIX_BUILD_TOP/phases" "$out/nix-support/phases"
    '';
  };
}
