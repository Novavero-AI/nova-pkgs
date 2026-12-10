#!/usr/bin/env bash
# The nix.conf no-default-substituter.sh writes for each set of arguments and
# each state of the directory, one case per rule.  CI's Shell cases job runs
# them, since a statement that is not written leaves a job that builds from a
# default cache and stays green.  Every case moves the
# directory with NIX_CONF_DIR, which nova-nix reads in place of the platform's
# directory, so the directory the script picks on a platform (%ProgramData%\nix
# on Windows) is left to the run of a job on that platform.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/no-default-substituter.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

# report LABEL WANT GOT: the file holds what it should.
report() {
  checked=$((checked + 1))
  if [ "$3" = "$2" ]; then
    printf 'ok    %s\n' "$1"
  else
    printf 'FAIL  %s\n' "$1"
    printf '      wanted: %s\n' "$2"
    printf '      got:    %s\n' "$3"
    failures=$((failures + 1))
  fi
}

# written DIR: the lines of the nix.conf in DIR, joined by a slash, so that a
# line that is missing, extra or blank shows.
written() {
  local content
  content=$(cat "$1/nix.conf" 2> /dev/null) || {
    echo "no file"
    return
  }
  printf '%s' "$content" | tr '\n' '/'
}

# run DIR [SETTING ...]: the script, with the directory DIR.
run() {
  local dir=$1
  shift
  NIX_CONF_DIR=$dir bash "$script" "$@" > /dev/null 2>&1
}

dir=$work/plain
run "$dir"
report "no setting leaves the statement alone" 'substituters =' "$(written "$dir")"

dir=$work/one
run "$dir" 'keep-failed = true'
report "a setting follows the statement" 'substituters =/keep-failed = true' "$(written "$dir")"

dir=$work/two
run "$dir" 'keep-failed = true' 'max-jobs = 1'
report "each setting is a line of its own, in order" 'substituters =/keep-failed = true/max-jobs = 1' "$(written "$dir")"

dir=$work/nested/not/yet/made
run "$dir"
report "a directory that does not exist is made" 'substituters =' "$(written "$dir")"

dir=$work/replaced
mkdir "$dir"
printf 'substituters = https://cache.example.org\nkeep-failed = true\n' > "$dir/nix.conf"
run "$dir"
report "a file already there is replaced, not added to" 'substituters =' "$(written "$dir")"

dir=$work/twice
run "$dir" 'keep-failed = true'
run "$dir" 'keep-failed = true'
report "a second run leaves what the first wrote" 'substituters =/keep-failed = true' "$(written "$dir")"

dir="$work/spaced/a directory with spaces"
run "$dir" 'keep-failed = true'
report "a directory name with spaces is one directory" 'substituters =/keep-failed = true' "$(written "$dir")"

# A statement that fails to write must fail the job that depends on it.
dir=$work/blocked
: > "$dir"
checked=$((checked + 1))
if run "$dir"; then
  printf 'FAIL  a directory that cannot be made fails the script\n'
  failures=$((failures + 1))
else
  printf 'ok    a directory that cannot be made fails the script\n'
fi

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
