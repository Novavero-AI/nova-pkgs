#!/usr/bin/env bash
# What keep-stderr.sh does with a command's stdout, stderr and exit status,
# one case per rule.  The Mes job runs these before it lets the script keep
# the stderr of its builds, since a record that misses a line is a check on
# the builds that passes what it should fail.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/keep-stderr.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

# The lines of the long case: more than a pipe's buffer holds, so that tee has
# to be waited for to have them all.
readonly MANY=20000

# report LABEL WANT GOT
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

# fresh COMMAND [ARGUMENT ...]: the script runs the command against a log
# that is not there yet.  What the script wrote to stdout is in $out, to
# stderr in $err, the log's lines in $kept, and its exit status in $status.
# Each of the three is its lines joined by a slash.
fresh() {
  rm -f "$work/log"
  again "$@"
}

# again COMMAND [ARGUMENT ...]: as fresh, against the log as it is.
again() {
  bash "$script" "$work/log" "$@" > "$work/out" 2> "$work/err"
  status=$?
  out=$(joined "$work/out")
  err=$(joined "$work/err")
  kept=$(joined "$work/log")
}

# joined FILE: its lines joined by a slash, or "no file".
joined() {
  local content
  content=$(cat "$1" 2> /dev/null) || {
    echo "no file"
    return
  }
  printf '%s' "$content" | tr '\n' '/'
}

fresh bash -c 'echo out; echo err >&2'
report "stdout stays stdout" 'out' "$out"
report "stderr is shown as it is" 'err' "$err"
report "stderr alone is kept" 'err' "$kept"

fresh bash -c 'exit 0'
report "a command that writes nothing leaves an empty log" '' "$kept"

fresh bash -c 'echo err >&2; exit 3'
report "a failing command's status is the script's" '3' "$status"
report "a failing command's stderr is kept" 'err' "$kept"

fresh bash -c 'echo err >&2'
report "a command that succeeds exits 0" '0' "$status"

fresh bash -c 'echo one >&2; echo two >&2'
again bash -c 'echo three >&2'
report "a second command's stderr is appended" 'one/two/three' "$kept"

fresh bash -c 'printf "%s\n" "$@" >&2' _ 'an argument with spaces' 'and another'
report "arguments reach the command whole" 'an argument with spaces/and another' "$kept"

fresh bash -c 'seq 1 "$@" >&2' _ "$MANY"
report "a long stderr is kept to its last line" "$MANY" "${kept##*/}"
report "a long stderr is shown to its last line" "$MANY" "${err##*/}"

piped=$(bash "$script" "$work/log" bash -c 'echo first; echo out; echo err >&2' 2> /dev/null | tail -n 1)
report "stdout reaches a pipe after the script" 'out' "$piped"

fresh no-such-command-here
report "a command that is not found fails the script" '127' "$status"

rm -f "$work/log"
bash "$script" > /dev/null 2>&1
report "no arguments fail" '1' "$?"

bash "$script" "$work/log" > /dev/null 2>&1
report "a log and no command fail" '1' "$?"

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
