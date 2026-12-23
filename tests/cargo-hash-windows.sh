#!/usr/bin/env bash
# Build tests/cargo-hash's packages on Windows: run the program built with
# cargoHash and compare what it prints with the answer the same workspace
# built with cargoLock gives, and check that each build that must stop does,
# with the message that says why.  The crates are fetched from crates.io.
#
# Usage: tests/cargo-hash-windows.sh NOVA_NIX
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

log=$(mktemp)
trap 'rm -f "$log"' EXIT
failures=0

fail() {
  echo "FAIL $1: $2" >&2
  cat "$log" >&2
  failures=$((failures + 1))
}

# refuses NAME MESSAGE: the build fails with MESSAGE.
refuses() {
  if "$nova_nix" build --no-link --expr "(import ./tests/cargo-hash).$1" > "$log" 2>&1; then
    fail "$1" "built"
  elif ! grep -qF -- "$2" "$log"; then
    fail "$1" "gave no message '$2'"
  else
    echo "ok $1"
  fi
}

# The store path is the last line of standard output, after the build's log.
if out=$("$nova_nix" build --no-link --expr "(import ./tests/cargo-hash).checks" 2> "$log"); then
  out=$(tail -n 1 <<< "$out" | tr -d '\r')
  if diff tests/ladder/rust-checks-answer.txt <("${out//\\//}/bin/checks.exe" | tr -d '\r') > "$log"; then
    echo "ok checks"
  else
    fail checks "printed another answer"
  fi
else
  fail checks "did not build"
fi

# The crates checks fetched are in the store now, under the hash and the
# version staleLock names too.
hash=$(sed -n 's/^  cargoHash = "\(.*\)";$/\1/p' tests/cargo-hash/default.nix)
refuses unknown "$hash"
refuses staleLock "the source's Cargo.lock is not the one its crates were fetched by"
refuses git "the source's Cargo.lock names the sources above, and only crates.io is supported"

((failures == 0))
