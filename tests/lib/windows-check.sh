# shellcheck shell=bash
# The common part of CI's Windows checks, tests/stage0-windows.sh,
# hello-windows.sh and tinycc-windows.sh.  Each sources it right after
# `set -euo pipefail`, which stops the script when cygpath fails, with its own
# argument still in $1, and its header says what the argument and the
# environment are.  Sourcing it moves to the repository's root and sets:
#
#   nova_nix         the nova-nix executable
#   scratch          a directory for scratch files, removed on exit
#   NO_SUBSTITUTER   the nix.conf line that names no substituter
#   NIX_CONFIG       exported, that line
#
# It defines step, take_sources and name_the_public_cache, and on_failure for
# a script to replace.

nova_nix=$(cygpath -u "${1:?the nova-nix executable}")
: "${CACHE_URL:?}" "${CACHE_PUBLIC_KEY:?}" "${RUNNER_TEMP:?}"

# A substituter, the caller's or nova-nix's default, would apply to every step
# until the script names one itself.  A plain assignment replaces both, and a
# --substituter flag still adds to the empty list.
readonly NO_SUBSTITUTER='substituters ='
export NIX_CONFIG=$NO_SUBSTITUTER

# The builds run from the repository's root, so a relative path to the
# executable, which cygpath has made a bash path, is made absolute here.  A bare
# name is found on PATH.
case $nova_nix in
  /*) ;;
  */*) nova_nix=$PWD/$nova_nix ;;
esac

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$(dirname "$(dirname "$here")")" || exit 1

scratch=$(mktemp -d "$(cygpath -u "$RUNNER_TEMP")/$(basename "$0" .sh).XXXXXX")

# What a failure prints before the scratch is removed.  A script with something
# to print defines its own.
on_failure() { :; }

# Runs on every exit and leaves the exit status as it was: scratch that cannot
# be removed is a warning, not a failure.  Errexit is off so that on_failure
# and the cleanup both finish.
finish() {
  local status=$?
  set +e
  if [ "$status" -ne 0 ]; then
    on_failure
  fi
  if ! rm -rf "$scratch"; then
    echo "::warning::could not remove $scratch"
  fi
  exit "$status"
}
trap finish EXIT

# step TITLE COMMAND...: runs the command as a group of the log, and stops the
# script with the title in an annotation if the command fails.  Errexit is off
# around the command so that its status is read here, and a command that needs
# it sets it again, as the scripts' subshells do.  Step is never called in a
# condition (`if step`, `step || ...`): bash ignores errexit inside whatever a
# condition runs, and a command's `set -e` does not bring it back.
step() {
  local title=$1 status
  shift
  echo "::group::$title"
  set +e
  "$@"
  status=$?
  set -e
  echo "::endgroup::"
  if [ "$status" -ne 0 ]; then
    echo "::error::$title failed with exit status $status"
    exit 1
  fi
}

# Every source the ladder and the package set's other packages fetch, from the
# public cache where it holds it, so the script's builds fetch none.  Rust's,
# which none of them uses, are left out.
take_sources() (
  bash .github/cache/realise-sources.sh "$nova_nix" ci/ladder-sources.nix
)

# The public cache as the substituter of the builds after it.  The text is
# what .github/cache/name-substituters.sh writes for the later steps of a job,
# which a script's own builds are not.  It runs in the script's own shell, so
# that the variable stays set.
name_the_public_cache() {
  NIX_CONFIG="substituters = $CACHE_URL
trusted-public-keys = $CACHE_PUBLIC_KEY"
  export NIX_CONFIG
  echo "substituters = $CACHE_URL"
}
