#!/usr/bin/env bash
# Build tests/ladder/import-paths.nix's checks and run what they make, on
# Windows: that each program and DLL the stdenv links has a slot for each DLL
# it imports, holds the store path of each that Windows does not provide, and
# loads them from there: from an empty directory with nothing else on PATH,
# through a profile's link, and after strip.
#
# The references the store records of them are read from the narinfo of a
# cache they were pushed to, in a step of the Stdenv stage after the push
# (.github/workflows/ladder.yml), since no command of nova-nix prints them.
#
# Usage: import-paths.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable
#
# No set -e: a check that fails is the output, not a reason to stop before
# the rest have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
nix=tests/ladder/import-paths.nix
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root" || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
status=0

ok() { echo "ok    $*"; }

bad() {
  echo "::error::$*"
  status=1
}

# output_of ATTR: builds it, and prints its path.
output_of() {
  local out
  if ! out=$("$nova_nix" build "$nix" -A "$1" 2> "$work/log" | tail -n 1); then
    echo "::error::$1 did not build:" >&2
    tail -n 30 "$work/log" >&2
    return 1
  fi
  cygpath -m "$out"
}

# same LABEL WANT GOT
same() {
  if [ "$2" = "$3" ]; then
    ok "$1"
  else
    bad "$1: wanted"
    printf '%s\n' "$2" "and got" "$3"
  fi
}

# run PROGRAM: what it prints from an empty directory, with only Windows' own
# directories on PATH, which msvcrt's text mode ends each line of with a
# carriage return.
run() {
  (cd "$work/empty" && PATH=$(cygpath -u "$SYSTEMROOT")/System32 "$1" 2>&1 || echo "exit $?") | tr -d '\r'
}

program=$(output_of program) || exit 1
after=$(output_of after) || exit 1

# The dllpath the fixup ran, which building program put in the store beside
# it.
dllpath=$("$nova_nix" eval --expr "(import ./. { }).dllpath.outPath" | tr -d '"\r')
dllpath=${program%/*}/${dllpath##*/}/bin/dllpath.exe

# imports FILE: each import that is not Windows' own, as KIND NAME PATH with
# the store directory and the hash left out, and the section's line.
imports() {
  "$dllpath" --list "$1" | tr '\\\t' '/ ' | grep -v -i -E '^static slot (kernel32|msvcrt|api-ms-win-[a-z0-9-]*)\.dll ' |
    sed -E 's| [A-Za-z]:/[^ ]*/[0-9a-z]{32}-| |' | sort
}

want=$(printf '%s\n' \
  'delayed slot right.dll import-paths-right/bin/right.dll' \
  'section 3 301' \
  'static slot left.dll import-paths-left/lib/left.dll' \
  'static slot right.dll import-paths-right/bin/right.dll')
same "a C program has a slot for each DLL, with its store path, one under lib and one delay-loaded" \
  "$want" "$(imports "$program/bin/import-paths.exe")"
same "strip keeps them" "$want" "$(imports "$program/bin/stripped.exe")"

left=$("$dllpath" --list "$program/bin/import-paths.exe" | tr "\\\\" / | sed -n 's|^static\tslot\tleft\.dll\t||p')
same "a DLL imports another store DLL by its path" \
  "$(printf '%s\n' 'section 3 301' 'static slot answer.dll import-paths-answer-one/bin/answer.dll')" \
  "$(imports "$left")"

want=$(printf '%s\n' "left.dll's answer: one" "right.dll's answer: two" \
  "right.dll's answer, delay-loaded: two" "LoadLibrary: plugin")
same "it runs from an empty directory, with two DLLs of one name" \
  "$want" "$(run "$program/bin/import-paths.exe")"
same "and stripped" "$want" "$(run "$program/bin/stripped.exe")"

if "$nova_nix" profile add "$(cygpath -w "$program")" --profile "$(cygpath -w "$work/profile")" > "$work/log" 2>&1; then
  same "and through a profile's link" "$want" "$(run "$work/profile/bin/import-paths.exe")"
else
  bad "nova-nix profile add failed: $(cat "$work/log")"
fi

same "a program whose input holds a copy of a DLL imports it from its own package" \
  "$(printf '%s\n' 'section 3 301' 'static slot plugin.dll import-paths-plugin/bin/plugin.dll')" \
  "$(imports "$after/bin/after.exe")"
same "and runs" "import: plugin" "$(run "$after/bin/after.exe")"

if cases=$(output_of cases); then
  ok "the fixup, under the ladder's bash: $(tail -n 1 "$cases")"
else
  status=1
fi

if linker=$(output_of linker); then
  while IFS= read -r line; do ok "the linker: $line"; done < "$linker"
else
  status=1
fi

exit "$status"
