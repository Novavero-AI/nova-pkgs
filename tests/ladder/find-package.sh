#!/usr/bin/env bash
# Build tests/ladder/find-package.nix's checks and run what they make, on
# Windows: each program from an empty directory with nothing but Windows' own
# directories on PATH and no DLL beside it, so that each finds its DLLs by the
# store paths the fixup wrote.
#
# Usage: find-package.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable
#
# No set -e: a check that fails is the output, not a reason to stop before
# the rest have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
nix=tests/ladder/find-package.nix
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root" || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
status=0

# run ATTR PATTERN: builds ATTR, whose bin is to hold its program alone, and
# runs that, whose output, less the carriage return the C library ends a line
# with, is to match the extended regular expression PATTERN whole.
run() {
  local out held got
  if ! out=$("$nova_nix" build "$nix" -A "$1" 2> "$work/log" | tail -n 1); then
    echo "::error::$1 did not build:" >&2
    tail -n 60 "$work/log" >&2
    status=1
    return
  fi
  out=$(cygpath -m "$out")
  held=$(ls -A "$out/bin")
  if [[ $held != check.exe ]]; then
    echo "::error::$1: wanted check.exe alone in bin and got ${held//$'\n'/ }"
    status=1
    return
  fi
  got=$(cd "$work/empty" && PATH=$(cygpath -u "$SYSTEMROOT")/System32 "$out/bin/check.exe" 2>&1 || echo "exit $?")
  got=${got//$'\r'/}
  if [[ $got =~ ^($2)$ ]]; then
    echo "ok    $1: $got"
  else
    echo "::error::$1: wanted $2 and got $got"
    status=1
  fi
}

number='[0-9]+\.[0-9]+\.[0-9]+'
for build in "" -ninja; do
  run "catch2_3$build" '.*All tests passed \(1 assertion in 1 test case\)'
  run "glfw$build" "GLFW $number Win32 WGL .* DLL"
  run "glm$build" "GLM $number, \\(1, 3, 3\\)"
  run "nlohmann_json$build" "nlohmann_json $number, 3 values, the second 2\.5"
  run "openssl$build" "OpenSSL $number, TLSv1\.3"
  run "raylib$build" "raylib [0-9.]+, 1x2, blue 255, length 5"
  run "sdl3$build" "SDL $number, offscreen, software, 64x48, blue 255"
done

exit "$status"
