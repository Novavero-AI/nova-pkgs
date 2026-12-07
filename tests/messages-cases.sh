#!/usr/bin/env bash
# What messages.sh decides for a nova-nix, one case per rule, with a stand-in
# for nova-nix that evaluates nothing and prints what the case gives it.  The
# suite runs these before the check, since a check that cannot fail is a run
# that tests nothing and stays green.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/messages.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

# The stand-in: it exits with STUB_STATUS and prints the file STUB_OUTPUT
# names, whatever it is asked to evaluate.
cat > "$work/nova-nix" <<'STUB'
#!/usr/bin/env bash
cat "$STUB_OUTPUT"
exit "$STUB_STATUS"
STUB
chmod +x "$work/nova-nix"

bash "$script" --list > "$work/messages"

# expect STATUS TEXT LABEL OUTPUT_STATUS OUTPUT: messages.sh, given a nova-nix
# that exits OUTPUT_STATUS printing the text OUTPUT, exits STATUS and prints a
# line holding TEXT.
expect() {
  local out got
  checked=$((checked + 1))
  printf '%s\n' "$5" > "$work/output"
  out=$(STUB_STATUS=$4 STUB_OUTPUT=$work/output bash "$script" "$work/nova-nix" 2>&1)
  got=$?
  if [ "$got" = "$1" ] && printf '%s\n' "$out" | grep -qF -- "$2"; then
    printf 'ok    %s\n' "$3"
  else
    printf 'FAIL  %s: exited %s, wanted %s and a line holding %s, printed:\n' "$3" "$got" "$1" "$2"
    printf '%s\n' "$out" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

expect 0 "all 13 cases passed" \
  "a nova-nix that refuses each case with its message passes" \
  1 "$(cat "$work/messages")"

expect 1 "FAIL  fetchurl refuses an unknown mirror site, naming the recipe's URL: evaluated" \
  "a nova-nix that evaluates a case fails it" \
  0 "$(cat "$work/messages")"

expect 1 "FAIL  fetchzip refuses no URL: exited 1, and printed no line holding fetchzip: provide exactly one of url or urls" \
  "a nova-nix that refuses with another message fails the case" \
  1 "error: something else"

expect 1 "13 of 13 cases failed" \
  "every case fails when nova-nix exits and says nothing of it" \
  1 ""

if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
