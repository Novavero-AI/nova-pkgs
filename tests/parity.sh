#!/usr/bin/env bash
# Hold nova-nix's reading of the package set to upstream Nix's: both
# evaluators print the same derivation graph for tests/graph/targets.nix, and
# both find the package set's fetchurl to have the identity of upstream's
# <nix/fetchurl.nix>.  A derivation path hashes every input of the
# derivation, so one graph that is the same in both shows each of the
# derivations in it to be.
#
# Usage: tests/parity.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable, which needs `derivation show
#             --recursive`, and finds <nix/fetchurl.nix> beside itself or in
#             NIX_DATA_DIR
#
# Needs upstream Nix's nix and nix-instantiate on PATH, at the default
# experimental features (nix derivation show is run with nix-command given by
# its flag), and jq.  parity-cases.sh shows each way it fails.
#
# Portable to bash 3.2, which is what macOS ships.  No set -e: a mismatch is
# the output, not a reason to stop before the rest of the checks have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
# The checks run from the repository's root, so a relative path to the
# executable is made absolute here.  A bare name is found on PATH.
case $nova_nix in
  /*) ;;
  */*) nova_nix=$PWD/$nova_nix ;;
esac

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$(dirname "$here")" || exit 1

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

# The cases of tests/parity/fetchurl-cases.nix, each an attribute that is true
# where the package set's fetchurl matches upstream's.
readonly FETCHURL_CASES="legacy sha256 sri order invalidUrls invalidHashes escapedUrl unicodeUrl"

# The derivations of a graph that the other lacks or has differently, by
# file name, for the report of a graph that differs.  A graph is
# `derivation show --recursive`'s JSON: a version and the derivations by file
# name.  jq, not the shell, expands the $ names in it.
# shellcheck disable=SC2016
readonly DIFFERENCES='
  ($nova[0]) as $n
  | ($upstream[0]) as $u
  | {
      version: [$n.version, $u.version],
      onlyNova: (($n.derivations | keys) - ($u.derivations | keys)),
      onlyUpstream: (($u.derivations | keys) - ($n.derivations | keys)),
      different: [
        $n.derivations | keys[] as $file
        | select($u.derivations[$file] != null and $u.derivations[$file] != $n.derivations[$file])
        | $file
      ]
    }'

# The graph of tests/graph/targets.nix in each evaluator, which is the same
# where jq prints both with sorted keys and one spacing.
graph() {
  local nova_out upstream_out
  checked=$((checked + 1))
  if ! bash tests/graph/dump.sh "$nova_nix" "$work/nova.json" "$work/store"; then
    printf 'FAIL  nova-nix could not print the graph of tests/graph/targets.nix\n'
    failures=$((failures + 1))
    return
  fi
  if ! nix derivation show --extra-experimental-features nix-command --recursive \
    --file tests/graph/targets.nix > "$work/upstream.json"; then
    printf 'FAIL  upstream Nix could not print the graph of tests/graph/targets.nix\n'
    failures=$((failures + 1))
    return
  fi
  nova_out=$(jq -S . "$work/nova.json") || nova_out=
  upstream_out=$(jq -S . "$work/upstream.json") || upstream_out=
  if [ -n "$nova_out" ] && [ "$nova_out" = "$upstream_out" ]; then
    printf 'ok    both print the same graph of tests/graph/targets.nix\n'
  else
    printf 'FAIL  the graphs of tests/graph/targets.nix differ:\n'
    jq -n --slurpfile nova "$work/nova.json" --slurpfile upstream "$work/upstream.json" "$DIFFERENCES" |
      sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

# fetchurl CASE: the case is true in both evaluators.
fetchurl() {
  local expr="(import ./tests/parity/fetchurl-cases.nix).$1" nova upstream
  checked=$((checked + 1))
  nova=$("$nova_nix" eval --expr "$expr" 2>&1)
  upstream=$(nix-instantiate --eval --expr "$expr" 2>&1)
  if [ "$nova" = true ] && [ "$upstream" = true ]; then
    printf 'ok    fetchurl %s matches upstream\n' "$1"
  else
    printf 'FAIL  fetchurl %s: nova-nix printed %s, and upstream Nix printed %s\n' "$1" "$nova" "$upstream"
    failures=$((failures + 1))
  fi
}

graph
for case_name in $FETCHURL_CASES; do
  fetchurl "$case_name"
done

if [ "$failures" -ne 0 ]; then
  printf '%s of %s checks failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s checks passed\n' "$checked"
