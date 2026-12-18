#!/usr/bin/env bash
# Check TinyCC, built from this package set by a nova-nix on Windows, and a
# program it compiles, run.  The build is the seed ladder's TinyCC stage
# (ci/rungs.nix): janneke's bootstrappable TinyCC compiled by MesCC on mes,
# each round's tcc compiling the next, TinyCC's own source compiled by the
# last of those rounds and then by itself, tinycc-native, and GNU make,
# busybox-w32 and the seed stdenv's applets, which tinycc-native compiles.
# Every derivation of the stage is built here and none is substituted, so
# the nova-nix runs each of the stage's kaem scripts, and the mes and tcc
# they start, as builders.  Then tests/ladder/tinycc.nix's native-hello,
# which tinycc-native compiles and links, is built, and runs here.  The
# record of those builds has to show it: .github/cache/no-substitution.sh
# fails on a path a substituter supplied, as one would be where nova-nix
# kept a substituter the script did not name, and on a record of no build.
#
# The stages under TinyCC, stage0-pe32's tools and GNU Mes, are taken from
# the public cache, which the seed ladder's runs on main publish: building
# them from the seed takes longer than TinyCC's own stage.  A change to any
# rung of them alters their store paths, and the cache lacks them until the
# ladder on main publishes them.  The change may be to this package set or
# to the nova-nix that builds it.  While the cache lacks a rung, the script
# says so in a `::notice::`, builds no TinyCC and exits 0.
#
# CI runs it as E2E (TinyCC) in .github/workflows/ci.yml.  The arguments,
# the environment and the exit status below are the interface nova-nix's CI
# calls at the commit of this repository that it locks, so a change to one
# needs a matching change there.
#
# Usage: tests/tinycc-windows.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable, with its share/ directory beside bin/
#             as a release archive lays them out, as a Windows or a bash path.
#             A relative path is taken from the working directory.
# Required environment:
#   CACHE_URL         the public cache's address
#   CACHE_PUBLIC_KEY  the key the cache signs with
#   RUNNER_TEMP       a directory for scratch files, as GitHub Actions sets
#                     it; the script removes what it made there, and warns
#                     when it cannot
# The script sets its own NIX_CONFIG: `substituters =`, except while it takes
# the stages under TinyCC, when it names the public cache, so no substituter
# comes from the caller's environment or nova-nix's default, and nothing the
# TinyCC stage holds is substituted.
#
# Run it in Git for Windows' bash, on a runner whose store holds nothing an
# earlier build left: a warm store would let nova-nix skip the builds this
# checks.  The script runs in the repository root, whichever directory it is
# started in, and reads the working directory only to resolve a relative
# NOVA_NIX.
#
# Each check is a group of the log and a failure is an `::error::` annotation
# that names it.  Exits 0 when TinyCC built and the program it compiled ran,
# and when the cache lacks a rung of the stages under it so that none was
# built, and 1 when a check or a build failed, or when the argument or a
# variable above is missing.
#
# Needs bash 4 or later, which Git for Windows has.
set -euo pipefail

nova_nix=$(cygpath -u "${1:?the nova-nix executable}")
: "${CACHE_URL:?}" "${CACHE_PUBLIC_KEY:?}" "${RUNNER_TEMP:?}"

# A substituter, the caller's or nova-nix's default, would apply to the steps
# before the script names the public cache, and would let the TinyCC stage be
# substituted.  A plain assignment replaces both, and a --substituter flag
# still adds to the empty list.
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
cd "$(dirname "$here")" || exit 1

scratch=$(mktemp -d "$(cygpath -u "$RUNNER_TEMP")/tinycc.XXXXXX")

# Runs on every exit and leaves the exit status as it was: scratch that cannot
# be removed is a warning, not a failure.  Errexit is off so that it finishes.
finish() {
  local status=$?
  set +e
  if ! rm -rf "$scratch"; then
    echo "::warning::could not remove $scratch"
  fi
  exit "$status"
}
trap finish EXIT

# step TITLE COMMAND...: runs the command as a group of the log, and stops the
# script with the title in an annotation if the command fails.  Errexit is off
# around the command so that its status is read here, and a command that needs
# it sets it again, as the subshells below do.  Step is never called in a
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
# public cache where it holds it, so the builds below fetch none.  Rust's,
# which no build here uses, are left out.
take_sources() (
  bash .github/cache/realise-sources.sh "$nova_nix" ci/ladder-sources.nix
)

# The public cache as the substituter, while the stages under TinyCC are
# taken.  The text is what .github/cache/name-substituters.sh writes for the
# later steps of a job, which this script's own builds are not.  It runs in
# the script's own shell, so that the variable stays set.
name_the_public_cache() {
  NIX_CONFIG="substituters = $CACHE_URL
trusted-public-keys = $CACHE_PUBLIC_KEY"
  export NIX_CONFIG
  echo "substituters = $CACHE_URL"
}

# substitute-rungs.sh, asked to defer, says whether the cache holds the whole
# Mes stage, stage0-pe32's tools among its rungs, in the `held` it
# writes to GITHUB_OUTPUT, which here is a file of the script's own, created
# empty beforehand so that a verdict it fails to write is read as none.
take_mes() (
  GITHUB_OUTPUT="$scratch/outputs" bash .github/cache/substitute-rungs.sh "$nova_nix" mes defer
)

# No substituter again, so that every build after this one runs here.  It
# runs in the script's own shell, so that the variable stays set.
name_no_substituter() {
  NIX_CONFIG=$NO_SUBSTITUTER
  export NIX_CONFIG
  echo "$NIX_CONFIG"
}

# The TinyCC stage's rungs, in the order ci/rungs.nix lists them.  Building
# a rung builds the rounds under it, so a later rung may find itself valid
# already.  The executable ends its lines as the platform does.
build_tinycc() (
  set -euo pipefail
  rungs='(import ./ci/rungs.nix).tinycc'
  count=$("$nova_nix" eval --expr "builtins.length $rungs" | tr -d '\r')
  # An empty list would pass having built nothing.
  [ "$count" -gt 0 ] || { echo "::error::rungs.nix lists no rung for the TinyCC stage"; exit 1; }
  for ((index = 0; index < count; index++)); do
    attr=$("$nova_nix" eval --expr "builtins.elemAt $rungs $index" | tr -d '"\r')
    start=$SECONDS
    bash .github/cache/keep-stderr.sh "$scratch/builds.log" "$nova_nix" build . -A "$attr" > /dev/null
    echo "== $attr valid after $((SECONDS - start)) s"
  done
)

# native-hello prints its first argument, or TinyCC, after Hello, and exits
# with its argument count.  msvcrt's stdout is a text stream, which writes
# each newline as a carriage return and a newline, so each output is checked
# against bytes the runner's own printf writes in that form.
run_hello() (
  set -euo pipefail
  out=$(bash .github/cache/keep-stderr.sh "$scratch/builds.log" "$nova_nix" build tests/ladder/tinycc.nix -A native-hello | tail -n 1)
  hello="$(cygpath -u "$out")/bin/hello.exe"
  [ -f "$hello" ] || { echo "::error::no bin/hello.exe in $out"; exit 1; }
  status=0
  runs() {
    local want_code=$1 want_out=$2 code=0
    shift 2
    "$hello" "$@" > "$scratch/out.txt" || code=$?
    printf '%s\r\n' "$want_out" > "$scratch/want.txt"
    if [ "$code" = "$want_code" ] && cmp "$scratch/want.txt" "$scratch/out.txt"; then
      echo "ok    hello.exe${*:+ $*} prints $want_out and exits $code"
    else
      echo "::error::hello.exe${*:+ $*} exited $code, not $want_code, and printed $(wc -c < "$scratch/out.txt") bytes:"
      od -A d -t x1 "$scratch/out.txt" | head -n 8
      status=1
    fi
  }
  runs 0 'Hello, TinyCC!'
  runs 1 'Hello, Windows!' Windows
  exit "$status"
)

# The record of the builds after the script named no substituter, read by
# no-substitution.sh once its own cases show it can fail.
check_no_substitution() (
  set -euo pipefail
  bash .github/cache/no-substitution-cases.sh
  bash .github/cache/no-substitution.sh "$scratch/builds.log"
)

step "Take the sources from the public cache" take_sources
step "Name the public cache as a substituter" name_the_public_cache
: > "$scratch/outputs"
step "Take stage0-pe32's tools and GNU Mes from the public cache" take_mes

held=$(sed -n 's/^held=//p' "$scratch/outputs")
case $held in
  true)
    step "Name no substituter" name_no_substituter
    step "Build the TinyCC stage" build_tinycc
    step "Run a program tinycc-native compiled" run_hello
    step "Check that no path was substituted" check_no_substitution
    echo "TinyCC built, and a program it compiled ran"
    ;;
  false)
    echo "::notice::no TinyCC was built here, since the stages under it are not all in the public cache"
    ;;
  *)
    echo "::error::substitute-rungs.sh did not say whether the public cache holds the Mes stage: held is '$held'"
    exit 1
    ;;
esac
