#!/usr/bin/env bash
# What pkgs/stdenv/windows/pre-hook.sh makes of the paths nova-nix hands a
# build on Windows, one case per rule, so that an output path left with a
# backslash in it, which configure writes into a Makefile where the backslash
# starts an escape, does not stand as one that passes.  Each case sources the
# hook in a fresh bash -e, as the stdenv's setup file does, with the
# environment the builder gives, and prints the variables the case names.
#
# Needs bash 4.2 or later, as the hook does for [[ -v ]], so not the bash 3.2
# macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

hook=$(dirname "${BASH_SOURCE[0]}")/../pkgs/stdenv/windows/pre-hook.sh
checked=0
failures=0

# The spellings nova-nix gives a build: an output with a backslash after the
# store directory, which is what the cases are about, and a build directory
# under the store directory.  Each is followed by what the hook makes of it.
store='C:\nix\store'
store_slashed='C:/nix/store'
build='C:\nix\store\build-1'
build_slashed='C:/nix/store/build-1'
out='C:\nix\store\d2kf9x7m3w5q8z1l4y6c0b2n1a3r5jhg-hello-1.0'
out_slashed='C:/nix/store/d2kf9x7m3w5q8z1l4y6c0b2n1a3r5jhg-hello-1.0'
dev='C:\nix\store\p7vq0cj4s2mx9a1b3d5f6g8h0k2l4n6r-hello-1.0-dev'
dev_slashed='C:/nix/store/p7vq0cj4s2mx9a1b3d5f6g8h0k2l4n6r-hello-1.0-dev'

# A flag naming a store path, joined to the store directory with a forward
# slash as a derivation's inputs are, and one with a backslash the package
# wrote on purpose.
flags='--with-as=C:\nix\store/abc-binutils/bin/as.exe --program-prefix=a\b'
flags_slashed='--with-as=C:/nix/store/abc-binutils/bin/as.exe --program-prefix=a\b'

# respell PASSES NAME=VALUE... -- VARIABLE...: source the hook PASSES times in
# a fresh bash -e whose environment is the NAME=VALUE words, and print each
# VARIABLE as NAME=VALUE.
respell() {
  local passes=$1 environment=()
  shift
  while [ "$1" != -- ]; do
    environment+=("$1")
    shift
  done
  shift
  # The script is the child shell's, so the single quotes keep this one from
  # expanding it.
  # shellcheck disable=SC2016
  env -i "${environment[@]}" "$BASH" -e -c '
    hook=$1 passes=$2
    shift 2
    while [ "$passes" -gt 0 ]; do
      . "$hook"
      passes=$((passes - 1))
    done
    for variable in "$@"; do
      printf "%s=%s\n" "$variable" "${!variable-}"
    done
  ' bash "$hook" "$passes" "$@"
}

# lines LINE...: the lines, as respell prints them.
lines() {
  printf '%s\n' "$@"
}

# expect LABEL WANT PASSES NAME=VALUE... -- VARIABLE...: respell prints WANT.
expect() {
  local label=$1 want=$2 got
  shift 2
  checked=$((checked + 1))
  got=$(respell "$@" 2>&1)
  if [ "$got" = "$want" ]; then
    printf 'ok    %s\n' "$label"
  else
    printf 'FAIL  %s: wanted\n' "$label"
    printf '%s\n' "$want" | sed 's/^/      /'
    printf '      and printed\n'
    printf '%s\n' "$got" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

expect "an output spelled with a backslash after the store directory has none after the hook" \
  "$(lines "out=$out_slashed")" \
  1 NIX_STORE="$store" NIX_BUILD_TOP="$build" out="$out" -- out

expect "each output the package names has none" \
  "$(lines "out=$out_slashed" "dev=$dev_slashed")" \
  1 NIX_STORE="$store" NIX_BUILD_TOP="$build" outputs='out dev' out="$out" dev="$dev" -- out dev

expect "the build directory, which lies under the store directory, and the store directory are each respelled" \
  "$(lines "NIX_BUILD_TOP=$build_slashed" "TMPDIR=$build_slashed" "NIX_STORE=$store_slashed")" \
  1 NIX_STORE="$store" NIX_BUILD_TOP="$build" TMPDIR="$build" out="$out" -- NIX_BUILD_TOP TMPDIR NIX_STORE

expect "a backslash a package writes on purpose stays where the store directory is respelled" \
  "$(lines "configureFlags=$flags_slashed")" \
  1 NIX_STORE="$store" NIX_BUILD_TOP="$build" configureFlags="$flags" out="$out" -- configureFlags

expect "running the hook again changes nothing" \
  "$(lines "out=$out_slashed" "dev=$dev_slashed" "NIX_BUILD_TOP=$build_slashed" "configureFlags=$flags_slashed")" \
  2 NIX_STORE="$store" NIX_BUILD_TOP="$build" outputs='out dev' out="$out" dev="$dev" configureFlags="$flags" -- out dev NIX_BUILD_TOP configureFlags

if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
