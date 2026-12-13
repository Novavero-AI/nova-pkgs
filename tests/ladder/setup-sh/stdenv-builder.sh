# The builder of the stdenv tests/ladder/bash.nix's setupSh sources: it
# writes $out/setup, the file a package's builder sources before its own
# commands.  setup holds the shell, the tools the build starts with and the
# setup hooks and compiler its packages take as inputs, then the preHook's
# commands, then the setup.sh the stdenv is given, which defines the phases
# and genericBuild.  It is the shape of a generic stdenv's builder, here run
# by the bash under test.
#
# The builder's environment sets out, initialPath, shell,
# defaultNativeBuildInputs, defaultBuildInputs, preHook and setup.
# shellcheck disable=SC2154

# The tools this script runs, mkdir and cat, are among initialPath's.  A
# word of the list is a store path spelled with a drive letter and
# backslashes, joined to its bin directory with a slash.
export PATH=
for i in $initialPath; do
  PATH=$PATH${PATH:+:}$i/bin
done

mkdir "$out"

# printf %q writes each value as the shell reads it back, backslashes of a
# store path included: setup would lose them where a value is written bare,
# and so would hold a SHELL no program can run.
{
  printf 'export SHELL=%q\n' "$shell"
  printf 'initialPath=%q\n' "$initialPath"
  printf 'defaultNativeBuildInputs=%q\n' "$defaultNativeBuildInputs"
  printf 'defaultBuildInputs=%q\n' "$defaultBuildInputs"
  echo "$preHook"
  cat "$setup"
} > "$out/setup"
