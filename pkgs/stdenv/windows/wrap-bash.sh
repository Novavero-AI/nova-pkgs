# shellcheck shell=bash
# The builder of default.nix's cc: writes the bootstrap stdenv's compiler,
# linker and resource compiler wrappers into $out/bin again, each with the
# bash that runs it for its #! line, and with ld-fixpath as the linker.
#
# Run by bash as the builder, which passes:
#   $bootstrapCc   the bootstrap stdenv's cc, whose scripts begin #!/bin/sh
#   $applets       busybox-w32's applets, for mkdir
#   $interpreter   the bash that runs a build, as a store path
#   $ldFixpath     ld-fixpath's ld.exe
#
# bash starts a script by reading its #! line itself and starting the
# program the line names, with the script as its argument.  /bin/sh is no
# program on Windows: the path is the current drive's, where none is, and a
# program in the store is the only kind a #! line can name.  GNU make reads
# the line as well and starts the interpreter by its path on the makefile's
# PATH (gnumake-native's package.nix says how), so the build's bash is on
# PATH.  Each wrapper is copied with its first line replaced, and the exec
# line of each compiler driver and of ld changed as follows.
#
# Every link the stdenv makes is ld-fixpath's, with --fixpath: each DLL name
# an image imports has room for a path, and .fixPath lists the names, so
# fixpath can rewrite a name later.  gcc-native-x86_64 runs the ld it was
# configured with by its path and takes no option for another, but the
# program it runs for a link is its linker spec, collect2 unless a specs
# file says otherwise.  $out/lib/fixpath.specs names ld-fixpath's ld.exe
# there, and adds --fixpath to the link spec; collect2 only passes its
# arguments on to ld for this target.  Each compiler driver's wrapper gives
# the driver that specs file after link.specs, and the one NIX_FIXPATH_SPECS
# names where a build sets it: setup-hooks/fixpath-dll-dirs.sh writes it,
# with --fixpath-dll-dir for each dependency's bin directory, so a program
# imports each DLL of a dependency by its absolute path in the store.  The
# ld wrapper runs ld-fixpath with --fixpath.
# shellcheck disable=SC2154

export PATH=$applets/bin
mkdir -p "$out/bin" "$out/lib"

# Forward slashes, which gcc and ld take and which a specs file keeps as they
# are.
linker=${ldFixpath//\\//}
specs=${out//\\//}/lib/fixpath.specs
printf '*linker:\n%s\n\n*link:\n+ --fixpath\n' "$linker" > "$specs"

# The driver's arguments end the exec line of cc-wrapper.sh and ld-wrapper.sh.
args=' "$@"'
for wrapper in "$bootstrapCc"/bin/*; do
  name=${wrapper##*/}
  mapfile -t lines < "$wrapper"
  {
    printf '#!%s\n' "$interpreter"
    for line in "${lines[@]:1}"; do
      if [[ $line == "exec "* ]]; then
        case $name in
          gcc | cc | g++ | c++)
            [[ $line == *"$args" ]] || { echo "wrap-bash.sh: $name's exec line does not end in$args" >&2; exit 1; }
            line="${line%"$args"} '-specs=$specs' \${NIX_FIXPATH_SPECS:+\"-specs=\$NIX_FIXPATH_SPECS\"}$args"
            ;;
          ld)
            [[ $line == *"$args" ]] || { echo "wrap-bash.sh: ld's exec line does not end in$args" >&2; exit 1; }
            line="exec '$linker' --no-insert-timestamp --fixpath$args"
            ;;
        esac
      fi
      printf '%s\n' "$line"
    done
  } > "$out/bin/$name"
done
