#!/usr/bin/env bash
# Fail unless the package set's fetchers, importCargoLock, buildRustPackage and
# stdenv refuse what they refuse with the message they give: evaluating each of
# these makes nova-nix exit non-zero and say the message.  The Nix tests check
# that the refusals happen (tests/eval/fetchurl.nix, fetchzip.nix,
# cargo-lock.nix, cargo-hash.nix); only what nova-nix prints shows the words,
# since a test inside the evaluation cannot read an error's message.
#
# Usage: messages.sh NOVA_NIX
#        messages.sh --list
#   NOVA_NIX  the nova-nix executable that evaluates the expressions
#   --list    print each message the cases look for, one to a line
#
# messages-cases.sh shows each way a case fails.
set -uo pipefail

# The SHA-256 of an archive no case fetches, as hex and as an SRI hash.
readonly SHA256=0d5f60154382fee10b114a1c34e785d8b1f492073ae2d3a6f7b147687b366aa0
readonly SRI=sha256-DV9gFUOC/uELEUocNOeF2LH0kgc64tOm97FHaHs2aqA=

readonly URL='url = "https://example.invalid/pkg.zip";'

nova_nix=${1:?the nova-nix executable, or --list}
# The executable is found from the repository's root below, so a relative
# path to it is made absolute here.  A bare name is found on PATH.
case $nova_nix in
  --list | /*) ;;
  */*) nova_nix=$PWD/$nova_nix ;;
esac
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
checked=0
failures=0

# The expressions import the repository's files by paths from its root.
cd "$root" || exit 1

# refuse LABEL EXPRESSION MESSAGE: evaluating EXPRESSION fails, and the
# error holds MESSAGE.
refuse() {
  local out got
  if [ "$nova_nix" = --list ]; then
    printf '%s\n' "$3"
    return
  fi
  checked=$((checked + 1))
  out=$("$nova_nix" eval --expr "$2" 2>&1)
  got=$?
  if [ "$got" = 0 ]; then
    printf 'FAIL  %s: evaluated, and printed:\n' "$1"
    printf '%s\n' "$out" | sed 's/^/      /'
    failures=$((failures + 1))
  elif printf '%s\n' "$out" | grep -qF -- "$3"; then
    printf 'ok    %s\n' "$1"
  else
    printf 'FAIL  %s: exited %s, and printed no line holding %s:\n' "$1" "$got" "$3"
    printf '%s\n' "$out" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

# fetchurl LABEL ARGUMENTS MESSAGE: fetchurl called with the attributes
# ARGUMENTS, whose urls are read.
fetchurl() {
  refuse "fetchurl refuses $1" \
    "builtins.concatStringsSep \"\\n\" ((import ./pkgs/build-support/fetchurl) { $2 sha256 = \"$SHA256\"; }).urls" \
    "$3"
}

# fetchzip LABEL ARGUMENTS MESSAGE: fetchzip called with the attributes
# ARGUMENTS, whose name is read.
fetchzip() {
  refuse "fetchzip refuses $1" "((import ./pkgs/build-support/fetchzip) { $2 }).name" "$3"
}

# cargoLock LABEL LOCK MESSAGE: importCargoLock called with the lock of
# tests/ladder/cargo-locks that has the name LOCK, whose crates are read.
cargoLock() {
  refuse "importCargoLock refuses $1" \
    "((import ./default.nix { }).rustPlatform.importCargoLock { lockFile = ./tests/ladder/cargo-locks/$2.lock; }).crates" \
    "$3"
}

fetchurl "an unknown mirror site, naming the recipe's URL" \
  'url = "mirror://nope/x";' \
  "fetchurl: unknown mirror site 'nope' in 'mirror://nope/x'"

fetchurl "a mirror URL with no path" \
  'url = "mirror://gnu";' \
  "fetchurl: malformed mirror URL 'mirror://gnu'"

fetchzip "a URL and a list of URLs together" \
  "$URL urls = [ \"https://b.invalid/x.zip\" ]; sha256 = \"$SHA256\";" \
  "fetchzip: provide exactly one of url or urls"

fetchzip "no URL" \
  "sha256 = \"$SHA256\";" \
  "fetchzip: provide exactly one of url or urls"

fetchzip "an unknown mirror site, naming the URL" \
  "url = \"mirror://nope/x\"; sha256 = \"$SHA256\";" \
  "fetchzip: unknown mirror site 'nope' in 'mirror://nope/x'"

fetchzip "a mirror URL with no path" \
  "url = \"mirror://gnu\"; sha256 = \"$SHA256\";" \
  "fetchzip: malformed mirror URL 'mirror://gnu'"

fetchzip "an ftp URL, which the HTTP client behind it cannot read" \
  "url = \"ftp://example.invalid/pkg.zip\"; sha256 = \"$SHA256\";" \
  "fetchzip: url must be an http or https URL without ASCII whitespace"

fetchzip "a URL with whitespace in it" \
  "url = \"https://example.invalid/a b.zip\"; sha256 = \"$SHA256\";" \
  "fetchzip: url must be an http or https URL without ASCII whitespace"

fetchzip "a stripRoot that is no boolean, as nixpkgs' conditional on it does" \
  "$URL sha256 = \"$SHA256\"; stripRoot = \"true\";" \
  "fetchzip: stripRoot must be a boolean"

fetchzip "both a sha256 and a hash" \
  "$URL sha256 = \"$SHA256\"; hash = \"$SRI\";" \
  "fetchzip: provide exactly one of sha256 or hash"

fetchzip "neither a sha256 nor a hash" \
  "$URL" \
  "fetchzip: provide exactly one of sha256 or hash"

cargoLock "a crate from a git repository, naming it and its source" git \
  "importCargoLock: bstr-1.14.0 comes from git+https://github.com/BurntSushi/bstr?rev=0123456789abcdef0123456789abcdef01234567#0123456789abcdef0123456789abcdef01234567, and only crates.io is supported"

cargoLock "a registry crate with no checksum, naming it" unchecked \
  "importCargoLock: itoa-1.0.19 has no checksum in the lock"

# buildRustPackage LABEL ATTRIBUTES MESSAGE: buildRustPackage called with the
# attributes ATTRIBUTES beside a name, a version and a source.
buildRustPackage() {
  refuse "buildRustPackage refuses $1" \
    "((import ./default.nix { }).rustPlatform.buildRustPackage { pname = \"x\"; version = \"1\"; src = ./tests/ladder/rust-checks; $2 }).drvPath" \
    "$3"
}

buildRustPackage "neither a cargoHash nor a cargoLock" "" \
  "buildRustPackage: x needs exactly one of cargoHash or cargoLock"

buildRustPackage "both a cargoHash and a cargoLock" \
  "cargoHash = \"$SRI\"; cargoLock.lockFile = ./tests/ladder/rust-checks/Cargo.lock;" \
  "buildRustPackage: x needs exactly one of cargoHash or cargoLock"

# stdenv LABEL ATTRIBUTES MESSAGE: the stdenv's mkDerivation called with
# the attributes ATTRIBUTES, whose name is read.
stdenv() {
  refuse "stdenv refuses $1" \
    "((import ./default.nix { }).stdenv.mkDerivation { name = \"x\"; $2 }).name" \
    "$3"
}

stdenv "__structuredAttrs, which its pre-hook cannot respell" \
  '__structuredAttrs = true;' \
  "stdenv.mkDerivation: x sets __structuredAttrs, which this stdenv does not support"

[ "$nova_nix" = --list ] && exit 0
if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
