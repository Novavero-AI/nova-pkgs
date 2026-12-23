#!/usr/bin/env bash
# Build every package nuStdenv builds, on Windows, and put each to work
# (tests/nu-stdenv/packages).
#
# Usage: tests/nu-stdenv-packages-windows.sh NOVA_NIX [NAME...]
#   NAME  a check of tests/nu-stdenv/packages/default.nix, all of them by default
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
shift
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

log=$(mktemp)
trap 'rm -f "$log"' EXIT
failures=0

names=("$@")
if ((${#names[@]} == 0)); then
  all=$("$nova_nix" eval --raw --expr \
    'builtins.concatStringsSep " " (builtins.attrNames (import ./tests/nu-stdenv/packages))') || exit 1
  read -ra names <<< "$all"
fi

for name in "${names[@]}"; do
  if "$nova_nix" build tests/nu-stdenv/packages -A "$name" --no-link > "$log" 2>&1; then
    echo "ok $name"
  else
    echo "FAIL $name" >&2
    tail -n 40 "$log" >&2
    failures=$((failures + 1))
  fi
done

((failures == 0))
