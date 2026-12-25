#!/usr/bin/env bash
# Run the package set's tests with a nova-nix; exit non-zero if any fails.
#
# Usage: tests/run.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable, which needs `derivation show
#             --recursive`, and finds <nix/fetchurl.nix> beside itself or in
#             NIX_DATA_DIR
#
# The tests, each of which evaluates with no store of its own:
#   tests/eval/*.nix    Nix tests of the package set and the files beside it,
#                       each evaluating to the list of its failures, which is
#                       empty where it passes (tests/lib/run-tests.nix)
#   tests/graph/*.nix   Nix tests of the derivation graph, which read the JSON
#                       tests/graph/dump.sh writes for tests/graph/targets.nix
#                       (the one dump is shared by all of them)
#   tests/messages.sh   the messages of what the package set refuses
#   tests/pc-folder.sh  what pkgs.pc makes of links and empty folders
#   tests/gmp-bases-digits.sh
#                       the digits of the patch to gmp's table generator
# The *-cases.sh scripts beside the shell checks run first, since a check
# that cannot fail is a run that tests nothing and stays green.
#
# Portable to bash 3.2, which is what macOS ships.  No set -e: a failure is
# the output, not a reason to stop before the rest of the tests have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
# The tests run from the repository's root, so a relative path to the
# executable is made absolute here.  A bare name is found on PATH.
case $nova_nix in
  /*) ;;
  */*) nova_nix=$PWD/$nova_nix ;;
esac

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(dirname "$here")
cd "$root" || exit 1

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
store=$work/store
dump=$work/graph.json
checked=0
failures=0

readonly GMP_PATCH=pkgs/ladder/gcc-core/gmp-bases-digits.patch

# What a Nix test prints where nothing failed.
readonly PASSED='[ ]'

fail() {
  failures=$((failures + 1))
}

# shell_test LABEL COMMAND [ARGUMENT...]: the command exits zero.
shell_test() {
  local label=$1 out
  shift
  checked=$((checked + 1))
  printf '== %s\n' "$label"
  if out=$("$@" 2>&1); then
    printf '%s\n' "$out"
  else
    printf '%s\n' "$out"
    printf 'FAIL  %s\n' "$label"
    fail
  fi
}

# nix_test FILE [EVAL_ARGUMENT...]: the file evaluates to the empty list.
# A failing test is named, and printed whole beneath its name.
nix_test() {
  local file=$1 out
  shift
  checked=$((checked + 1))
  if out=$("$nova_nix" eval --store "$store" --strict "$@" "$file" 2>&1) && [ "$out" = "$PASSED" ]; then
    printf 'ok    %s\n' "$file"
  else
    printf 'FAIL  %s\n' "$file"
    printf '%s\n' "$out" | grep -oE 'name = "([^"\\]|\\.)*"' | sed 's/^/      /'
    printf '%s\n' "$out" | sed 's/^/      > /'
    fail
  fi
}

# The cases of the shell checks, each of which has to pass.
shell_cases() {
  local status=0 script
  for script in tests/messages-cases.sh tests/gmp-bases-digits-cases.sh; do
    bash "$script" || status=1
  done
  return "$status"
}

shell_test "the cases of the shell checks" shell_cases
shell_test "tests/messages.sh" bash tests/messages.sh "$nova_nix"
shell_test "tests/pc-folder.sh" bash tests/pc-folder.sh "$nova_nix"
shell_test "tests/gmp-bases-digits.sh" bash tests/gmp-bases-digits.sh "$GMP_PATCH"

for file in tests/eval/*.nix; do
  nix_test "$file"
done

printf '== the derivation graph\n'
if bash tests/graph/dump.sh "$nova_nix" "$dump" "$store"; then
  for file in tests/graph/*.nix; do
    # targets.nix is what the dump is made of, not a test of it.
    [ "$file" = tests/graph/targets.nix ] && continue
    nix_test "$file" --argstr dump "$dump"
  done
else
  printf 'FAIL  tests/graph/dump.sh: nova-nix could not print the graph, so no graph test ran\n'
  checked=$((checked + 1))
  fail
fi

if [ "$failures" -ne 0 ]; then
  printf '%s of %s checks failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s checks passed\n' "$checked"
