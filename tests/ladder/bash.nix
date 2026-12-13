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
let
  pkgs = import ../.. { };
  inherit (pkgs) bash busybox-w32;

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
in
{
  inherit probe scripts;

  checks = derivation {
    name = "bash-checks";
    system = "x86_64-windows";
    builder = "${bash}/bin/bash.exe";
    args = [ ./bash-checks/checks.sh ];
    inherit probe scripts;
    allowSubstitutes = false;
  };
}
