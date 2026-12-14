#!/usr/bin/env bash
# Write the derivation graph of the package set's targets, as the JSON
# `nova-nix derivation show --recursive` prints, for the tests of this
# directory to read.
#
#   tests/graph/dump.sh NOVA_NIX OUTPUT STORE
#
# derivation show writes the derivations it evaluates to the store, as
# upstream's does, so nova-nix keeps them in the directory STORE names; the
# paths in the graph are still under /nix/store.  nova-nix finds
# <nix/fetchurl.nix> beside its executable or in NIX_DATA_DIR.
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $0 NOVA_NIX OUTPUT STORE" >&2
  exit 2
fi

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
"$1" derivation show --store "$3" --recursive --no-pretty "$here/targets.nix" > "$2"
