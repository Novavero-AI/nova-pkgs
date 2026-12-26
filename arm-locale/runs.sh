# The builder of default.nix's runs: locale-probe and then fork-probe, each many
# times, with every line they write in $out.  fork-probe's lines go through a
# file, as in tests/ladder/bash-checks/checks.sh.

# The builder's environment sets out, probe and scripts.
# shellcheck shell=bash disable=SC2154

set -eu

readonly LOCALE_PROBE_RUNS=100
readonly FORK_PROBE_RUNS=20

exec > "$out"

PATH="$probe\\bin:$scripts\\bin"

run () {
  local program=$1 count=$2 status line
  while ((count-- > 0)); do
    status=0
    "$program" > lines.out 2>&1 || status=$?
    while IFS= read -r line; do
      echo "$program: $line"
    done < lines.out
    echo "$program exited $status"
  done
}

run locale-probe "$LOCALE_PROBE_RUNS"
run fork-probe "$FORK_PROBE_RUNS"
