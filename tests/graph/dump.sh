#!/usr/bin/env bash
# Write the derivation graph of the package set's targets, as the JSON
# `nova-nix derivation show --recursive` prints, for the tests of this
# directory to read.
#
#   tests/graph/dump.sh NOVA_NIX OUTPUT
#
# nova-nix needs no store for it, and finds <nix/fetchurl.nix> beside its
# executable or in NIX_DATA_DIR.
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage: $0 NOVA_NIX OUTPUT" >&2
  exit 2
fi

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
"$1" derivation show --recursive --no-pretty "$here/targets.nix" > "$2"
