#!/usr/bin/env bash
# The mode ladder-mode.sh prints for each event and ref, and for a pull
# request's lists of changed files, one case per rule and per edge.  Ladder
# (mode) runs these before it lets the script decide a run's mode, since a
# wrong skip is a run that tests nothing and stays green.  What is light is
# classify-cases.sh's to pin; the lists here show that a light one skips and
# any other takes the rungs from the cache.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/ladder-mode.sh
checked=0
failures=0

readonly MAIN=refs/heads/main
readonly PULL=refs/pull/1/merge

# report WANT GOT LABEL
report() {
  checked=$((checked + 1))
  if [ "$2" = "$1" ]; then
    printf 'ok    %-10s %s\n' "$2" "$3"
  else
    printf 'FAIL  %-10s %s (expected %s)\n' "${2:-nothing}" "$3" "$1"
    failures=$((failures + 1))
  fi
}

# expect WANT EVENT REF [PATH ...]: the mode for an event on a ref with these
# changed paths, each ended by a NUL.  The label quotes each path as the
# shell reads it, so a space or a newline inside one shows.
expect() {
  local want=$1 event=$2 ref=$3 got label
  shift 3
  label="$event $ref"
  if [ $# -gt 0 ]; then label="$label $(printf '%q ' "$@")"; fi
  got=$(if [ $# -gt 0 ]; then printf '%s\0' "$@"; fi | bash "$script" "$event" "$ref" 2> /dev/null)
  report "$want" "$got" "${label% }"
}

# A pull request that changes documentation alone.
expect skip pull_request "$PULL" README.md
expect skip pull_request "$PULL" CONTRIBUTING.md
expect skip pull_request "$PULL" changelog.d/seed-stdenv.md
expect skip pull_request "$PULL" LICENSE NOTICE
expect skip pull_request "$PULL" 'READ ME.md'
expect skip pull_request "$PULL" docs/bootstrap.md
expect skip pull_request "$PULL" docs/bootstrap-ladder.svg

# A pull request that changes anything else takes the rungs from the cache,
# the recipes and the fixtures included.
expect substitute pull_request "$PULL" pkgs/by-name/he/hello/package.nix
expect substitute pull_request "$PULL" pkgs/ladder/gcc46/package.nix
expect substitute pull_request "$PULL" pkgs/stdenv/windows/default.nix
expect substitute pull_request "$PULL" lib/default.nix
expect substitute pull_request "$PULL" default.nix
expect substitute pull_request "$PULL" ci/rungs.nix
expect substitute pull_request "$PULL" ci/nova-nix.json
expect substitute pull_request "$PULL" tests/ladder/mes.nix
expect substitute pull_request "$PULL" .github/workflows/ci.yml
expect substitute pull_request "$PULL" .github/workflows/ladder.yml
expect substitute pull_request "$PULL" .github/cache/ladder-mode.sh
expect substitute pull_request "$PULL" .github/tier/light-paths.txt
expect substitute pull_request "$PULL" .gitattributes
expect substitute pull_request "$PULL" 'pkgs/a file.nix'

# One file that is not light decides, whatever comes with it.
expect substitute pull_request "$PULL" README.md ci/rungs.nix
expect substitute pull_request "$PULL" docs/bootstrap.md pkgs/by-name/he/hello/package.nix
expect substitute pull_request "$PULL" changelog.d/seed-stdenv.md ci/nova-nix.json

# A name that only resembles a document.
expect substitute pull_request "$PULL" LICENSE.txt

# Markdown is light at the root and in docs/ alone.
expect skip pull_request "$PULL" docs/notes.md
expect substitute pull_request "$PULL" pkgs/README.md
expect substitute pull_request "$PULL" tests/README.md
expect substitute pull_request "$PULL" .github/pull_request_template.md

# A rename arrives as both names, and the one it leaves counts.
expect substitute pull_request "$PULL" NOTES.md pkgs/Notes.md
expect substitute pull_request "$PULL" README.md pkgs/README.md
expect skip pull_request "$PULL" README.md OVERVIEW.md

# A pull request with no changed file runs the ladder.
expect substitute pull_request "$PULL"

# A path holding a newline is one path: read by lines, it would pass for two
# documents.
expect substitute pull_request "$PULL" $'README.md\nchangelog.d/name.md'

# A last path that no NUL ends is still read.
report substitute "$(printf 'README.md\0ci/rungs.nix' | bash "$script" pull_request "$PULL" 2> /dev/null)" 'a last path with no NUL'

# A push to main takes the rungs from the cache, whatever it changes, and a
# light change alone does not skip it.
expect substitute push "$MAIN"
expect substitute push "$MAIN" README.md
expect substitute push "$MAIN" ci/rungs.nix

# Every other run builds the ladder from the seed: a push to a ref but main,
# the daily run, a dispatched run on any branch, and an event no rule names.
expect seed push refs/heads/some-branch
expect seed schedule "$MAIN"
expect seed workflow_dispatch "$MAIN"
expect seed workflow_dispatch refs/heads/some-branch
expect seed repository_dispatch "$MAIN"

# Without an event and a ref the script decides nothing.
report '' "$(bash "$script" 2> /dev/null < /dev/null)" 'no arguments'
report '' "$(bash "$script" pull_request 2> /dev/null < /dev/null)" 'an event without a ref'

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
