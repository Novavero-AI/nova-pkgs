#!/usr/bin/env bash
# Build tests/nu-stdenv's packages on Windows: run the programs nuStdenv builds, and
# check that each build it refuses fails with the message that says why, and
# where the phase list is at fault, before any phase runs.
#
# Usage: tests/nu-stdenv-windows.sh NOVA_NIX
#
# The messages in single quotes are Nushell's, with its backquotes and $env.
# shellcheck disable=SC2016
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

log=$(mktemp)
trap 'rm -f "$log"' EXIT
failures=0

fail() {
  echo "FAIL $1: $2" >&2
  cat "$log" >&2
  failures=$((failures + 1))
}

# runs NAME PROGRAM OUTPUT: the package's program prints OUTPUT.
runs() {
  local out printed
  # The store path is the last line of standard output, after the build's log.
  if ! out=$("$nova_nix" build --no-link --expr "(import ./tests/nu-stdenv).$1" 2> "$log"); then
    fail "$1" "did not build"
    return
  fi
  out=$(tail -n 1 <<< "$out" | tr -d '\r')
  printed=$("${out//\\//}/bin/$2" | tr -d '\r')
  if [[ $printed == "$3" ]]; then echo "ok $1"; else fail "$1" "printed '$printed'"; fi
}

# builds NAME: the package builds.
builds() {
  if "$nova_nix" build --no-link --expr "(import ./tests/nu-stdenv).$1" > "$log" 2>&1; then
    echo "ok $1"
  else
    fail "$1" "did not build"
  fi
}

# refuses NAME MESSAGE: the build fails with MESSAGE, and runs no phase.
refuses() {
  if "$nova_nix" build --no-link --expr "(import ./tests/nu-stdenv).$1" > "$log" 2>&1; then
    fail "$1" "built"
  elif ! grep -qF -- "$2" "$log"; then
    fail "$1" "gave no message '$2'"
  elif grep -q '^phase ' "$log"; then
    fail "$1" "ran a phase"
  else
    echo "ok $1"
  fi
}

# stops_in NAME PHASE MESSAGE: the build fails with MESSAGE in PHASE.
stops_in() {
  if "$nova_nix" build --no-link --expr "(import ./tests/nu-stdenv).$1" > "$log" 2>&1; then
    fail "$1" "built"
  elif ! grep -q "^phase $2" "$log" || ! grep -qF -- "$3" "$log"; then
    fail "$1" "gave no message '$3'"
  else
    echo "ok $1"
  fi
}

# unrunnable NAME PROGRAM: the package builds, and Windows does not start its
# program, which shows that dllUser runs by the path and not by chance.
unrunnable() {
  local out
  if ! out=$("$nova_nix" build --no-link --expr "(import ./tests/nu-stdenv).$1" 2> "$log"); then
    fail "$1" "did not build"
    return
  fi
  out=$(tail -n 1 <<< "$out" | tr -d '\r')
  if "${out//\\//}/bin/$2" > "$log" 2>&1; then fail "$1" "ran"; else echo "ok $1"; fi
}

runs hello hello.exe "Hello from nuStdenv!"
runs greeter greeter.exe \
  "Hello from libgreet, a dependency built from source by nova-nix!"
runs attributes hello.exe "Hello from nuStdenv!"
runs dllUser user.exe "Hello from greet.dll!"
unrunnable namedDll user.exe
builds sharing
builds flags
builds skipped
builds testInputs
builds noTestInputs
builds provided
builds notProvided
builds providedTwice
builds goodStrings
builds rust
stops_in missingDll fixup 'imports greet.dll, which is in neither the output nor a'
stops_in toolDll fixup 'imports greet.dll, which is in neither the output nor a'
stops_in twoDlls fixup 'which is in more than one place:'
refuses badFlag 'Did you mean: `--source-root`?'
refuses badType 'expected string, found list<string>'
refuses badFlags 'expected list<string>, found string'
refuses badVariable "Did you mean '\$buildFlags'?"
refuses badOrder 'phase install is listed before build, which it runs after'
refuses badAttribute 'unpakcPhase changes no phase this build lists'
refuses badHook 'preConfiguer changes no phase this build lists'
refuses badSwitch 'doCheck is a code, not true or false'
refuses badSlot 'preBuildPhases is a code, not a list of phases'
refuses badSettings 'buildPhase gives settings to a phase that is the package'\''s own code'
refuses badKind 'unpackPhase is a bool, not nu code, as a string'
refuses bashAttribute 'cmakeFlags is no attribute of nuStdenv'
refuses twoProviders 'several tools provide the build phase: tool, other-tool'
refuses misplaced 'tool provides phases, and is in buildInputs'
refuses oldInputs 'nativeBuildInputs takes tools, as cmake, and buildInputs libraries'
refuses badString 'a string holds $env. as text, not the value'
refuses unusedPatches 'no patch phase that runs to apply them'
stops_in noMakefile build 'has no makefile'
stops_in noTests check 'the makefile has no target check or test'
stops_in noScript configure 'the source has no ./configure-other'
stops_in nothingInstalled install 'put nothing into $out'
stops_in noSource unpack 'the package has no src'
stops_in badGenerator configure 'is neither Unix Makefiles nor Ninja'

# A stdenv library, a nuStdenv program that links it and a stdenv build that runs
# the program: tests/nu-stdenv/interop.
if "$nova_nix" build --no-link --expr "(import ./tests/nu-stdenv/interop).check" > "$log" 2>&1; then
  echo "ok interop"
else
  fail interop "did not build"
fi
if "$nova_nix" build --no-link --expr "(import ./tests/nu-stdenv/interop).wrong" > "$log" 2>&1; then
  fail "interop wrong" "built"
elif ! grep -qF "multiply.exe printed '6 * 7 = 42', not '6 * 7 = 41'" "$log"; then
  fail "interop wrong" "gave another message"
else
  echo "ok interop wrong"
fi

# The directory of nova-nix as an entry of this shell's PATH, whose entries a
# colon separates, so one that begins D:\ would be two.
nova_nix_dir=$(dirname "$(command -v "$nova_nix")")
if command -v cygpath > /dev/null; then nova_nix_dir=$(cygpath -u "$nova_nix_dir"); fi

# places NAME FAULT: tools/nu-stdenv-build fails and gives the line of
# tests/nu-stdenv/errors/default.nix that is marked as at fault for FAULT.
places() {
  local line
  line=$(grep -n "# at fault: $2\$" tests/nu-stdenv/errors/default.nix | head -n 1 | cut -d : -f 1)
  if PATH="$nova_nix_dir:$PATH" \
    ./tools/nu-stdenv-build.cmd tests/nu-stdenv/errors -A "$1" --no-link > "$log" 2>&1; then
    fail "place $1" "built"
  elif ! grep -qF "tests\\nu-stdenv\\errors\\default.nix:$line:" "$log"; then
    fail "place $1" "did not give line $line"
  else
    echo "ok place $1"
  fi
}

places running running
places parsing parsing
places attribute attribute
places dependency running
places twice twice
places setting setting
places variable variable
places literal literal

# nova-nix alone gives the Nix file, the attribute and the code's line.
for place in running:buildPhase:2 parsing:buildPhase:3 attribute:postBuild:2 setting:configurePhase.flags:1; do
  IFS=: read -r name code line <<< "$place"
  if "$nova_nix" build tests/nu-stdenv/errors -A "$name" --no-link > "$log" 2>&1; then
    fail "phase line $name" "built"
  elif ! grep -qF "\\.phases\\tests\\nu-stdenv\\errors\\default.nix - $code.nu:$line:" "$log"; then
    fail "phase line $name" "did not give line $line of $code"
  else
    echo "ok phase line $name"
  fi
done

((failures == 0))
