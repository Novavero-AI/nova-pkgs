#!/usr/bin/env bash
# Build tests/ladder/vulkan.nix's checks and run what they make, on Windows:
# each program from an empty directory with nothing but Windows' own
# directories on PATH, so that each finds its DLLs by the store paths the
# fixup wrote.
#
# Usage: vulkan.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable
#
# No set -e: a check that fails is the output, not a reason to stop before
# the rest have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
nix=tests/ladder/vulkan.nix
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root" || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
status=0

# run ATTR PROGRAM PATTERN: builds ATTR and runs its PROGRAM, whose output,
# less the carriage return the C library ends a line with, is to match the
# extended regular expression PATTERN whole.
run() {
  local out got
  if ! out=$("$nova_nix" build "$nix" -A "$1" 2> "$work/log" | tail -n 1); then
    echo "::error::$1 did not build:" >&2
    tail -n 60 "$work/log" >&2
    status=1
    return
  fi
  out=$(cygpath -m "$out")
  got=$(cd "$work/empty" && PATH=$(cygpath -u "$SYSTEMROOT")/System32 "$out/bin/$2.exe" 2>&1 || echo "exit $?")
  got=${got//$'\r'/}
  if [[ $got =~ ^($3)$ ]]; then
    echo "ok    $1: $got"
  else
    echo "::error::$1: wanted $3 and got $got"
    status=1
  fi
}

number='[0-9]+\.[0-9]+\.[0-9]+'
# The loader is to be the package's, in the store, and not the one a GPU
# driver installs in System32.
loader="Vulkan loader $number from .*[\\/]nix[\\/]store[\\/][0-9a-z]{32}-vulkan-loader-$number\.0[\\/]bin[\\/]vulkan-1\.dll"
for build in "" -ninja; do
  run "headers$build" headers "Vulkan headers $number"
  run "loader$build" loader "$loader"
  run "shaders$build" shaders $'GLSL: SPIR-V 1\\.3, valid\nHLSL: SPIR-V 1\\.3, valid'
done
run pkg-config loader "$loader"

exit "$status"
