#!/usr/bin/env bash
# The verdict gate.sh gives on the results of the jobs CI passed needs, one
# case per rule.  The Shell cases job runs these, since CI passed is the check
# branch protection requires, and a check that cannot fail passes every
# change.
#
# Needs jq.  Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/gate.sh
checked=0
failures=0

# Every job CI passed needs, as gate.sh judges them.
readonly JOBS="ascii actionlint shell-cases changelog tier nova-nix eval-linux parity stage0-windows e2e-hello e2e-tinycc rust-windows nu-stdenv-windows"

# The needs object in which every job succeeded, Tier among them, without the
# Tier job's output: needs TIER adds it.
base='{}'
for job in $JOBS; do
  base=$(jq -c --arg job "$job" '.[$job] = {result: "success", outputs: {}}' <<< "$base")
done

# report WANT GOT LABEL
report() {
  checked=$((checked + 1))
  if [ "$2" = "$1" ]; then
    printf 'ok    %-5s %s\n' "$2" "$3"
  else
    printf 'FAIL  %-5s %s (expected %s)\n' "${2:-nothing}" "$3" "$1"
    failures=$((failures + 1))
  fi
}

# needs TIER [JOB=RESULT ...]: the needs object in which every job succeeded
# but for these, with TIER as the Tier job's output: light or full, or empty
# for an output the job set to nothing, or none for no output at all, which
# is what a Tier job that was skipped or failed leaves.
needs() {
  local tier=$1 json=$base pair
  shift
  if [ "$tier" != none ]; then
    json=$(jq -c --arg tier "$tier" '.tier.outputs.tier = $tier' <<< "$json")
  fi
  for pair in "$@"; do
    json=$(jq -c --arg job "${pair%%=*}" --arg result "${pair#*=}" '.[$job].result = $result' <<< "$json")
  done
  printf '%s' "$json"
}

# expect WANT TIER [JOB=RESULT ...]: pass or fail, for the Tier job's output
# TIER, as needs takes it, and these results.
expect() {
  local want=$1 tier=$2 got=pass label
  shift 2
  needs "$tier" "$@" | bash "$script" > /dev/null 2>&1 || got=fail
  label="tier ${tier:-empty}"
  if [ $# -gt 0 ]; then label="$label, $*"; fi
  report "$want" "$got" "$label"
}

# Everything succeeded, on every kind of change.
expect pass full
expect pass light
expect pass ''
expect pass none

# A light pull request may skip the jobs the Tier job gates, and the ones
# that follow from them, all or some.
expect pass light nova-nix=skipped eval-linux=skipped parity=skipped stage0-windows=skipped e2e-hello=skipped e2e-tinycc=skipped rust-windows=skipped nu-stdenv-windows=skipped
expect pass light nova-nix=skipped
expect pass light eval-linux=skipped
expect pass light parity=skipped
expect pass light stage0-windows=skipped
expect pass light e2e-hello=skipped
expect pass light e2e-tinycc=skipped
expect pass light rust-windows=skipped
expect pass light nu-stdenv-windows=skipped

# It may skip nothing else.
expect fail light ascii=skipped
expect fail light actionlint=skipped
expect fail light shell-cases=skipped
expect fail light changelog=skipped
expect fail light nova-nix=skipped ascii=skipped
expect fail light tier=skipped ascii=skipped

# Any other change may skip nothing, the gated jobs included.
expect fail full nova-nix=skipped
expect fail full eval-linux=skipped
expect fail full parity=skipped
expect fail full stage0-windows=skipped
expect fail full e2e-hello=skipped
expect fail full e2e-tinycc=skipped
expect fail full rust-windows=skipped
expect fail full nu-stdenv-windows=skipped
expect fail full ascii=skipped
expect fail '' nova-nix=skipped
expect fail '' stage0-windows=skipped
expect fail none nova-nix=skipped
expect fail none stage0-windows=skipped

# A job that did not succeed fails it, on every kind of change.
expect fail full ascii=failure
expect fail full nova-nix=failure
expect fail light nova-nix=failure
expect fail light stage0-windows=failure
expect fail light e2e-hello=cancelled
expect fail light actionlint=failure
expect fail full shell-cases=cancelled
expect fail none rust-windows=cancelled
expect fail full changelog=timed_out
expect fail full eval-linux=unknown
expect fail light parity=failure

# The Tier job is not judged, and its output alone matters: a Tier job that
# failed or was skipped leaves the output empty or missing, so every job has
# to run.
expect pass '' tier=skipped
expect pass none tier=skipped
expect pass '' tier=failure
expect pass none tier=failure
expect pass none tier=cancelled
expect fail '' tier=failure nova-nix=skipped
expect fail none tier=failure nova-nix=skipped
expect fail none tier=failure stage0-windows=skipped

# What gate.sh says about a job.
verdict=$(needs light nova-nix=skipped ascii=failure | bash "$script" 2> /dev/null)
report yes "$(grep -qx 'ok   nova-nix: skipped, a light pull request skips it' <<< "$verdict" && echo yes || echo no)" 'a skip a light pull request may make is said so'
report yes "$(grep -qx 'FAIL ascii: failure, it did not succeed' <<< "$verdict" && echo yes || echo no)" 'a failure is named'
verdict=$(needs full ascii=skipped | bash "$script" 2> /dev/null)
report yes "$(grep -qx 'FAIL ascii: skipped, it was skipped and the pull request is not light' <<< "$verdict" && echo yes || echo no)" 'a skip on a pull request that is not light is named'
verdict=$(needs none | bash "$script" 2> /dev/null)
report yes "$(grep -qx 'tier: none' <<< "$verdict" && echo yes || echo no)" 'a missing tier is printed as none'
verdict=$(needs '' | bash "$script" 2> /dev/null)
report yes "$(grep -qx 'tier: none' <<< "$verdict" && echo yes || echo no)" 'an empty tier is printed as none'
verdict=$(needs light ascii=failure | bash "$script" 2> /dev/null)
report yes "$(grep -qx '::error::ascii: failure, it did not succeed' <<< "$verdict" && echo yes || echo no)" 'a failure is annotated as an error naming the job'
verdict=$(needs light | bash "$script" 2> /dev/null)
report no "$(grep -q '^::error::' <<< "$verdict" && echo yes || echo no)" 'a pass is annotated with no error'
verdict=$(printf 'not json' | bash "$script" 2> /dev/null)
report yes "$(grep -qx 'FAIL the needs are no JSON object of jobs, so there is nothing to judge' <<< "$verdict" && echo yes || echo no)" 'input that is no JSON says so'

# Input it cannot judge fails: no job, a job with no result, no JSON and no
# object at all, and an argument, which it does not take.
outcome() {
  local got=pass
  "$@" > /dev/null 2>&1 || got=fail
  echo "$got"
}
report fail "$(printf '{}' | outcome bash "$script")" 'no job at all'
report fail "$(printf '{"tier":{"result":"success","outputs":{"tier":"full"}}}' | outcome bash "$script")" 'no job but the Tier job'
report fail "$(printf '{"ascii":{"outputs":{}}}' | outcome bash "$script")" 'a job with no result'
report fail "$(printf 'not json' | outcome bash "$script")" 'input that is no JSON'
report fail "$(printf '[]' | outcome bash "$script")" 'an array, which is no needs object'
report fail "$(printf '{"tier":"light"}' | outcome bash "$script")" 'a Tier job that is no object'
report fail "$(printf '' | outcome bash "$script")" 'empty input'
report fail "$(needs full | outcome bash "$script" full)" 'an argument'

# ci.yml and the gate agree on the jobs.  CI passed needs every job of ci.yml
# but itself and the merge queue's verdict, these cases list the same jobs,
# and each job a light pull request may skip is one of them.  A job added to
# ci.yml and left out of CI passed would fail nothing, so this is where it
# is found.
here=$(dirname "$script")
workflow=$here/../workflows/ci.yml
defined=$(awk '/^jobs:$/ { in_jobs = 1; next } in_jobs && /^  [a-z][a-z0-9-]*:$/ { sub(/^  /, ""); sub(/:$/, ""); print }' "$workflow" |
  grep -vx -e ci-passed -e merge-queue-verdict | sort | tr '\n' ' ')
needed=$(awk '/^  ci-passed:$/ { found = 1; next } found && /^    needs: \[/ { sub(/^    needs: \[/, ""); sub(/\]$/, ""); gsub(/, /, "\n"); print; exit }' "$workflow" |
  sort | tr '\n' ' ')
listed=$(tr ' ' '\n' <<< "$JOBS" | sort | tr '\n' ' ')
skips=$(sed -n 's/^readonly LIGHT_SKIPS="\(.*\)"$/\1/p' "$here/gate.sh")
# Each case pattern opens with a parenthesis, which bash 3.2 needs inside
# $(...).
unknown=$(for job in $skips; do case " $defined" in (*" $job "*) ;; (*) printf '%s ' "$job" ;; esac; done)
report "$defined" "$needed" 'CI passed needs every job of ci.yml but itself and the merge queue verdict'
report "$defined" "$listed" 'these cases list every job of ci.yml'
report '' "$unknown" 'the jobs a light pull request may skip are jobs of ci.yml'
report yes "$(if [ -n "$skips" ]; then echo yes; else echo no; fi)" 'gate.sh lists the jobs a light pull request may skip'

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
