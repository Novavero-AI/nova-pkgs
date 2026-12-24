#!/usr/bin/env bash
# Fail unless each check of a tests/ladder file wrote the lines of its answer.
#
# A check here is a derivation whose output is a text file, such as what a
# program a rung's compiler built printed, and FIXTURE-CHECK-answer.txt beside
# the file holds the lines it has to have.  Every check is built and compared,
# whatever became of the one before it, so that the log shows each that fails.
#
# Usage: compare-answers.sh NOVA_NIX FIXTURE CHECK..., from the repository root
#   NOVA_NIX   the nova-nix executable
#   FIXTURE    the name of a file in tests/ladder, without its .nix
#   CHECK      an attribute of that file
#
# Needs cygpath, since nova-nix prints a Windows path.  Portable to bash 3.2,
# which is what macOS ships.
set -uo pipefail

if [ $# -lt 3 ]; then
  echo "usage: compare-answers.sh NOVA_NIX FIXTURE CHECK..." >&2
  exit 1
fi
nova_nix=$1
fixture=$2
shift 2

status=0
for check in "$@"; do
  expected=tests/ladder/$fixture-$check-answer.txt
  if [ ! -f "$expected" ]; then
    echo "::error::$check has no answer to compare with: $expected is missing"
    status=1
    continue
  fi
  if ! out=$("$nova_nix" build "tests/ladder/$fixture.nix" -A "$check" | tail -n 1); then
    echo "::error::$check of tests/ladder/$fixture.nix did not build"
    status=1
    continue
  fi
  lines=$(cygpath -u "$out")
  if cmp "$expected" "$lines"; then
    echo "ok    $check wrote the lines of $expected"
  else
    echo "::error::$check's lines differ from $expected:"
    diff "$expected" "$lines"
    status=1
  fi
done
exit "$status"
