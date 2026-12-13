# The package set's bash, as the Bash (Windows) CI jobs check it.  checks is
# a build whose builder is bash itself, running bash-checks/checks.sh,
# which writes what it checked to $out for CI to compare with
# bash-checks-answer.txt; probe, which the stdenv builds, holds the
# programs it runs, and scripts holds the #! scripts it runs.  Each forbids
# substitutes, as the checks kaem builds do (see check.nix), so CI builds
# them on every run.
#
# probe holds probe, which checks.sh drives to see how bash starts programs,
# and fork-probe, which is the port's fork.c and main.c in a program of its
# own, loaded at its preferred address.  fork-probe-aslr is the same program
# left to the loader's address randomisation, to show whether processes of
# one image share a base.
#
# setupSh is a package whose builder is bash, running nixpkgs' generic
# stdenv's setup.sh as that stdenv's packages do: the stdenv's own builder
# writes the file a package sources first, from the setup.sh fetched at the
# fixed revision below, and the package's builder (setup-sh/source-stdenv.sh)
# sources it and runs genericBuild on a C program with a makefile.  Its
# output holds the program, which CI runs, and the phases that ran, which
# CI compares with setup-sh-answer.txt.
#
# The make that runs recipes through bash is gnumake-native, in both.  The
# TinyCC build, gnumake, runs a recipe that needs a shell from a batch file
# whose lines end in CR LF, and bash reads the CR as part of each line's last
# word; gnumake-native's package.nix says why its make runs no such file.
let
  pkgs = import ../.. { };
  inherit (pkgs) bash busybox-w32 fetchurl gnumake-native;

  # The bash that runs every builder below, as the checks do, and that the
  # stdenv names as its shell.
  shell = "${bash}/bin/bash.exe";

  probe = pkgs.stdenv.mkDerivation {
    name = "bash-probe";
    src = ./bash-checks;
    port = ../../pkgs/by-name/ba/bash/win32;
    dontConfigure = true;
    allowSubstitutes = false;
    buildPhase = ''
      $CC -O2 -o probe.exe probe.c
      cp -r "$port" win32
      chmod -R u+w win32
      sources="win32/io.c win32/proc.c win32/signals.c win32/misc.c win32/fork.c win32/main.c fork-probe.c"
      $CC -O2 -D_FILE_OFFSET_BITS=64 -Iwin32/include -Iwin32 -Wl,--disable-dynamicbase -o fork-probe.exe $sources
      $CC -O2 -D_FILE_OFFSET_BITS=64 -Iwin32/include -Iwin32 -o fork-probe-aslr.exe $sources
    '';
    installPhase = ''
      mkdir -p "$out/bin"
      cp probe.exe fork-probe.exe fork-probe-aslr.exe "$out/bin"
    '';
  };

  # greet: a script whose #! line names bash by its store path with no
  # .exe, as a script nixpkgs patches names its interpreter.  relay: one
  # whose #! line names probe, with an argument, which bash starts itself,
  # as Windows starts no #! script.
  scripts = derivation {
    name = "bash-scripts";
    system = "x86_64-windows";
    builder = "${busybox-w32}/bin/busybox.exe";
    args = [
      "sh"
      "-e"
      (builtins.toFile "bash-scripts.sh" ''
        mkdir -p "$out/bin"
        printf '#!%s\necho hello from a script\nexit 4\n' "$interpreter" > "$out/bin/greet"
        printf '#!%s cat\n' "$relayInterpreter" > "$out/bin/relay"
      '')
    ];
    interpreter = "${bash}/bin/bash";
    relayInterpreter = "${probe}/bin/probe";
    allowSubstitutes = false;
  };

  # nixpkgs' generic stdenv's setup.sh at one revision, which the stdenv
  # below sources a build with.
  setupScript = fetchurl {
    url = "https://raw.githubusercontent.com/NixOS/nixpkgs/5eb598da22ce76bc18ec85ecc1de66ca838b3514/pkgs/stdenv/generic/setup.sh";
    sha256 = "6d4bedeeb9a40cca94eed15bea2ce3ab77f65908470c62b62399ba9b04ac02ab";
  };

  # The stdenv a package sources, with what nixpkgs' sets for a host that is
  # neither ELF nor Mach-O: bash as the shell, busybox's applets and
  # gnumake-native on PATH, and the compiler and the recording hook as setup
  # hooks the build takes as inputs (setup-sh/stdenv-builder.sh writes the
  # file).
  setupStdenv = derivation {
    name = "setup-sh-stdenv";
    system = "x86_64-windows";
    builder = shell;
    args = [
      "-e"
      ./setup-sh/stdenv-builder.sh
    ];
    inherit shell;
    initialPath = [
      pkgs.seedStdenv.applets
      gnumake-native
    ];
    defaultNativeBuildInputs = [
      ./setup-sh/record-phases.sh
      pkgs.stdenv.cc
    ];
    defaultBuildInputs = [ ];
    preHook = ''
      export NIX_DONT_SET_RPATH=1
      export NIX_NO_SELF_RPATH=1
    '';
    setup = setupScript;
    allowSubstitutes = false;
  };

  # The package.  unpackCmd copies the source directory where setup.sh's own
  # unpack would pass cp options that busybox's cp lacks.  makeFlags give
  # the makefile the output as its PREFIX, as a package's own do.
  setupSh = derivation {
    name = "setup-sh-hello";
    system = "x86_64-windows";
    builder = shell;
    args = [
      "-e"
      ./setup-sh/source-stdenv.sh
      ./setup-sh/package-builder.sh
    ];
    stdenv = setupStdenv;
    src = ./setup-sh/hello;
    unpackCmd = ''cp -r "$curSrc" "$(stripHash "$curSrc")"'';
    CC = "gcc";
    makeFlags = "PREFIX=$(out)";
    doCheck = "1";
    allowSubstitutes = false;
  };
in
{
  inherit probe scripts setupSh;

  checks = derivation {
    name = "bash-checks";
    system = "x86_64-windows";
    builder = shell;
    args = [ ./bash-checks/checks.sh ];
    inherit probe scripts shell;
    make = "${gnumake-native}/bin/make.exe";
    ls = "${pkgs.seedStdenv.applets}/bin/ls.exe";
    allowSubstitutes = false;
  };
}
