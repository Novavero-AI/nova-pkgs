#!/usr/bin/env bash
# Build arm-locale/default.nix's runs and count each line the probes wrote, so
# that a line in every run is told from one in some.
#
# Usage: tally.sh NOVA_NIX, from the repository root
set -euo pipefail

nova_nix=${1:?the nova-nix executable}

# The bytes of a wrong name can differ in each run, so these many are shown and
# not counted.  A name that is not text reaches the log through cat -v.
readonly SHOWN=12
readonly VARIES='bytes: |its parent [0-7]+ and'

export LC_ALL=C
out=$("$nova_nix" build arm-locale/default.nix -A runs --no-out-link | tail -n 1)
lines=$(cygpath -u "$out")

echo "== how many times each line was written"
grep -a -v -E "$VARIES" "$lines" | sort | uniq -c | cat -v
echo "== the first $SHOWN lines that give a wrong name"
grep -a -E "$VARIES" "$lines" | sed -n "1,${SHOWN}p" | cat -v || true
