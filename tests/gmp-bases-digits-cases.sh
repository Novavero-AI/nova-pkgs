#!/usr/bin/env bash
# What gmp-bases-digits.sh decides for a patch, one case per rule.  The suite
# runs these before the check, since a check that cannot fail is a run that
# tests nothing and stays green.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/gmp-bases-digits.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

# patch [WRONG [OMIT [EXTRA]]]: a patch that adds a quoted digit string for
# each base from 2 to 256, as the real one does.  The digits of
# the base WRONG are a millionth too large, those of OMIT are left out, and
# EXTRA adds a string for a base past the table's.  A removed line holds a
# string no patch should count, and so does a line with fewer places.
patch() {
  awk -v wrong="${1:-0}" -v omit="${2:-0}" -v extra="${3:-0}" '
    BEGIN {
      print "--- a/gen-bases.c"
      print "+++ b/gen-bases.c"
      print "@@ -1,3 +1,3 @@"
      print "-  \"0.5000000000000000\","
      print "+  /* a value of one place, \"0.5\" */"
      for (base = 2; base <= 256; base++) {
        if (base == omit) continue
        value = log(2) / log(base)
        if (base == wrong) value += 1.0e-6
        printf "+  \"%.16f\",\n", value
      }
      if (extra) print "+  \"0.0000000000000000\","
    }
  ' > "$work/patch"
}

# expect STATUS TEXT LABEL [WRONG [OMIT [EXTRA]]]: gmp-bases-digits.sh's
# verdict on the patch, exits STATUS and prints a line holding TEXT.
expect() {
  local out got
  checked=$((checked + 1))
  patch "${4:-0}" "${5:-0}" "${6:-0}"
  out=$(bash "$script" "$work/patch" 2>&1)
  got=$?
  if [ "$got" = "$1" ] && printf '%s\n' "$out" | grep -qF -- "$2"; then
    printf 'ok    %s\n' "$3"
  else
    printf 'FAIL  %s: exited %s, wanted %s and a line holding %s, printed:\n' "$3" "$got" "$1" "$2"
    printf '%s\n' "$out" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

expect 0 "the patch has the digits of log 2 / log base for each of the 255 bases" \
  "a digit string for each base that is its value passes, and a removed line or a string of fewer places is not one"

expect 1 "::error::base 100 has the digits " \
  "the digits of one base a millionth off fail, naming the base" \
  100

expect 1 "::error::the patch has 254 digit strings, and the table has 255 bases" \
  "a base with no digits fails by the count" \
  0 200

expect 1 "::error::the patch has 256 digit strings, and the table has 255 bases" \
  "a string past the last base fails by the count" \
  0 0 1

if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
