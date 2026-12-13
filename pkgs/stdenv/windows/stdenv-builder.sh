# shellcheck shell=bash
# The builder of default.nix's stdenv: it writes $out/setup, the file a
# package's builder sources before its own commands.  setup holds the shell,
# the tools the build starts with and the setup hooks and compiler its
# packages take as inputs, then the preHook's commands, then the setup.sh
# the stdenv is given, which defines the phases and genericBuild.  It is the
# builder of nixpkgs' generic stdenv, run by bash.
#
# The builder's environment sets out, shell, initialPath,
# defaultNativeBuildInputs, preHook and setup.
# shellcheck disable=SC2154

# The tools this script runs, mkdir and cat, are among initialPath's.  A
# word of the list is a store path, C:\nix\store/<hash>-<name>, joined to
# its bin directory with a slash.
export PATH=
for i in $initialPath; do
  PATH=$PATH${PATH:+:}$i/bin
done

mkdir "$out"

# The words setup holds are forward-slashed paths, as pre-hook.sh spells the
# paths the build hands over: setup.sh makes SHELL the CONFIG_SHELL that
# configure writes into Makefiles, where a backslash starts an escape, and
# the lists become PATH, which every program the build starts reads.
{
  printf 'export SHELL=%q\n' "${shell//\\//}"
  printf 'initialPath=%q\n' "${initialPath//\\//}"
  printf 'defaultNativeBuildInputs=%q\n' "${defaultNativeBuildInputs//\\//}"
  printf '%s\n' "$preHook"
  cat "$setup"
} > "$out/setup"
