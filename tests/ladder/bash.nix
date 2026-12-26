# The package set's bash, as the Bash (Windows) CI jobs check it.  checks is
# a build whose builder is bash itself, running bash-checks/checks.sh,
# which writes what it checked to $out for CI to compare with
# bash-checks-answer.txt; probe, which the bootstrap stdenv builds, holds the
# programs it runs, and scripts holds the #! scripts it runs.  Each forbids
# substitutes, as the checks kaem builds do (see check.nix), so CI builds
# them on every run.
#
# probe holds probe, which checks.sh drives to see how bash starts programs
# and to read the headers of bash.exe and fork-probe.exe, so that the checks
# fail unless both ask for address randomisation; and fork-probe, which is
# the port's fork.c and main.c in a program of its own, linked as bash is,
# with the address randomisation the linker gives an image by default; and
# names, the program of the stdenv's check of names.
#
# The make that runs recipes through bash is gnumake-native.  The TinyCC
# build, gnumake, runs a recipe that needs a shell from a batch file whose
# lines end in CR LF, and bash reads the CR as part of each line's last word;
# gnumake-native's package.nix says why its make runs no such file.  The
# stdenv that runs nixpkgs' setup.sh under this bash, with that make, is
# checked by stdenv.nix's phases.
let
  pkgs = import ../.. { };
  inherit (pkgs) bash busybox-w32 gnumake-native;

  # The bash that runs the checks as their builder.
  shell = "${bash}/bin/bash.exe";

  probe = pkgs.bootstrapStdenv.mkDerivation {
    name = "bash-probe";
    src = ./bash-checks;
    port = ../../pkgs/by-name/ba/bash/win32;
    names = ./stdenv-names/names.c;
    dontConfigure = true;
    allowSubstitutes = false;
    buildPhase = ''
      $CC -O2 -o probe.exe probe.c
      $CC -O2 -o names.exe "$names" -lshell32
      cp -r "$port" win32
      chmod -R u+w win32
      sources="win32/io.c win32/proc.c win32/signals.c win32/misc.c win32/fork.c win32/main.c fork-probe.c"
      $CC -O2 -D_FILE_OFFSET_BITS=64 -Iwin32/include -Iwin32 -o fork-probe.exe $sources
    '';
    installPhase = ''
      mkdir -p "$out/bin"
      cp probe.exe names.exe fork-probe.exe "$out/bin"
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
in
{
  inherit probe scripts;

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
