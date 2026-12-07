#!/usr/bin/env bash
# Fail unless the digit strings in gcc-core's patch to gmp's table generator
# are the values the generator computes: for each base from 2 to 256, in
# order, log 2 / log base, to within a tolerance far outside their rounding
# to sixteen places and any host's log, and far inside the gap between two
# bases' values.  The patch writes the table from these digits in place of
# the build machine's log, so that the table does not depend on the machine;
# tests/eval/gmp-bases-digits.nix holds the rest of the patch.
#
# Usage: gmp-bases-digits.sh PATCH
#   PATCH  pkgs/by-name/gc/gcc-core/gmp-bases-digits.patch
#
# Needs only awk, whose log is the host's.  gmp-bases-digits-cases.sh shows
# each failure.
set -euo pipefail

patch=${1:?the patch}

readonly FIRST_BASE=2
readonly LAST_BASE=256
readonly TOLERANCE=1.0e-15

# A digit string is a quoted value of one digit, a point and sixteen places,
# on a line the patch adds.
awk -v first="$FIRST_BASE" -v last="$LAST_BASE" -v tolerance="$TOLERANCE" '
  /^\+/ && !/^\+\+\+ / {
    rest = substr($0, 2)
    while (match(rest, /"[01]\.[0-9]+"/)) {
      value = substr(rest, RSTART + 1, RLENGTH - 2)
      rest = substr(rest, RSTART + RLENGTH)
      if (length(value) != 18) continue
      base = first + count
      count++
      if (base > last) continue
      difference = value - log(2) / log(base)
      if (difference < 0) difference = -difference
      if (difference >= tolerance) {
        printf "::error::base %d has the digits %s, which are not log 2 / log %d\n", base, value, base
        failed = 1
      }
    }
  }
  END {
    wanted = last - first + 1
    if (count != wanted) {
      printf "::error::the patch has %d digit strings, and the table has %d bases\n", count, wanted
      failed = 1
    }
    if (!failed) printf "ok    the patch has the digits of log 2 / log base for each of the %d bases\n", wanted
    exit failed
  }
' "$patch"
