# runs: fork-probe and locale-probe, run many times by runs.sh, whose lines go
# to $out.  The derivation has the name, the builder and the environment of
# tests/ladder/bash.nix's checks, so that a probe starts with the environment it
# has there, which the C library copies into the process's heap.
let
  pkgs = import ../. { };
  ladder = import ../tests/ladder/bash.nix;
  shell = "${pkgs.bash}/bin/bash.exe";

  # fork-probe as tests/ladder/bash.nix builds it, and locale-probe the same way.
  probe = pkgs.bootstrapStdenv.mkDerivation {
    name = "bash-probe";
    src = ../tests/ladder/bash-checks;
    port = ../pkgs/by-name/ba/bash/win32;
    localeProbe = ./locale-probe.c;
    dontConfigure = true;
    allowSubstitutes = false;
    buildPhase = ''
      cp -r "$port" win32
      chmod -R u+w win32
      cp "$localeProbe" locale-probe.c
      sources="win32/io.c win32/proc.c win32/signals.c win32/misc.c win32/fork.c win32/main.c"
      for program in fork-probe locale-probe; do
        $CC -O2 -D_FILE_OFFSET_BITS=64 -Iwin32/include -Iwin32 -o "$program.exe" $sources "$program.c"
      done
    '';
    installPhase = ''
      mkdir -p "$out/bin"
      cp fork-probe.exe locale-probe.exe "$out/bin"
    '';
  };
in
{
  runs = derivation {
    name = "bash-checks";
    system = "x86_64-windows";
    builder = shell;
    args = [ ./runs.sh ];
    inherit probe shell;
    inherit (ladder) scripts;
    make = "${pkgs.gnumake-native}/bin/make.exe";
    ls = "${pkgs.seedStdenv.applets}/bin/ls.exe";
    allowSubstitutes = false;
  };
}
