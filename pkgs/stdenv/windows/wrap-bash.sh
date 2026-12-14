# shellcheck shell=bash
# The builder of default.nix's cc: writes the bootstrap stdenv's compiler,
# linker and resource compiler wrappers into $out/bin again, each with the
# bash that runs it for its #! line.
#
# Run by bash as the builder, which passes:
#   $bootstrapCc   the bootstrap stdenv's cc, whose scripts begin #!/bin/sh
#   $applets       busybox-w32's applets, for mkdir
#   $interpreter   the bash that runs a build, as a store path
#
# bash starts a script by reading its #! line itself and starting the
# program the line names, with the script as its argument.  /bin/sh is no
# program on Windows: the path is the current drive's, where none is, and a
# program in the store is the only kind a #! line can name.  GNU make reads
# the line as well and starts the interpreter by its path on the makefile's
# PATH (gnumake-native's package.nix says how), so the build's bash is on
# PATH.  Nothing else in a wrapper depends on the shell that runs it, so each is
# copied with its first line replaced.
# shellcheck disable=SC2154

export PATH=$applets/bin
mkdir -p "$out/bin"

for wrapper in "$bootstrapCc"/bin/*; do
  mapfile -t lines < "$wrapper"
  {
    printf '#!%s\n' "$interpreter"
    printf '%s\n' "${lines[@]:1}"
  } > "$out/bin/${wrapper##*/}"
done
