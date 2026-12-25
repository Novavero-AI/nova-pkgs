#!/usr/bin/env bash
# Fail unless the package set's fetchers, importCargoLock, stdenv and pc,
# ci/channel.nix and init/cmake.nix refuse what they refuse with the message
# they give: evaluating each of these makes nova-nix exit non-zero and say the
# message.
# The cases are here and not in a Nix test, since a test inside the evaluation
# cannot read an error's message: only what nova-nix prints shows the words.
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
  elif grep -qF -- "$3" <<< "$out"; then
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

cargoLock "a crate from another registry, naming it and its source" registry \
  "importCargoLock: bstr-1.14.0 comes from sparse+https://crates.example.invalid/index/, and only crates.io and git repositories are supported"

cargoLock "a registry crate with no checksum, naming it" unchecked \
  "importCargoLock: itoa-1.0.19 has no checksum in the lock"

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

refuse "ci/channel.nix refuses a package with no description, naming it" \
  'builtins.toJSON (import ./ci/channel.nix { pkgs = import ./. { overlays = [ (final: prev: { brotli = prev.brotli // { meta = { }; }; }) ]; }; })' \
  "ci/channel.nix: brotli has no description to list it with"

refuse "ci/channel.nix refuses a package of a group there is not, naming both" \
  'builtins.toJSON (import ./ci/channel.nix { pkgs = import ./. { overlays = [ (final: prev: { brotli = prev.brotli // { meta = prev.brotli.meta // { group = "Library"; }; }; }) ]; }; })' \
  "ci/channel.nix: brotli is of the group Library, which is none of Build tools, Games and graphics, Libraries, Programs"

# The expression is nova-nix's to read, and the shell leaves it as it is.
# shellcheck disable=SC2016
refuse "init/cmake.nix names the download that fails" \
  '(import ./init/cmake.nix {
    project = toString ./tests; name = "x"; names = { }; pkgs.lib = import ./lib;
    servers.file = _: throw "no answer";
    look = _: file: {
      status = "1\n"; fetched = "words\n";
      asked = builtins.toJSON {
        cmd = "FetchContent_Declare"; file = "CMakeLists.txt"; line = 1;
        args = [ "words" "URL" "https://example.invalid/words.zip" ];
      };
    }.${file} or "";
  }).refusal' \
  "while fetching words, which the project downloads"

# pc LABEL SETTINGS MESSAGE: pkgs.pc called with the attributes SETTINGS,
# whose plan is read.
pc() {
  refuse "pkgs.pc refuses $1" "builtins.toJSON ((import ./default.nix { }).pc { $2 })" "$3"
}

pc "a setting there is not, naming the one that is near" \
  'explorer.showFileExtension = true;' \
  "pkgs.pc: there is no setting explorer.showFileExtension; did you mean showFileExtensions?"

pc "a setting there is not, naming all there are where none is near" \
  'explorer.icons = true;' \
  "pkgs.pc: there is no setting explorer.icons, only fullContextMenu, openToThisPC, showFileExtensions, showHiddenFiles"

pc "a setting there is not in an imported file, with its place" \
  'imports = [ ./tests/lib/pc-misspelled.nix ];' \
  "tests/lib/pc-misspelled.nix:3); did you mean environment?"

pc "a value of another type, naming the setting" \
  'theme.dark = "yes";' \
  "pkgs.pc: theme.dark takes true or false, not a string"

pc "a file that is given as a string, which could be meant as either" \
  'files.".gitconfig" = "gitconfig";' \
  'pkgs.pc: files.".gitconfig" takes a path such as ./gitconfig or { text = "..."; }, not a string'

pc "a registry value of a type with no value" \
  'registry."HKCU\\A".b = { type = "dword"; };' \
  'pkgs.pc: registry."HKCU\\A".b takes a number, a string, a list of strings or { type = "..."; value = ...; }, not { type = a string; }'

pc "a list with something else than strings in it" \
  'environment.path = [ "C:\\a" ./folder ];' \
  "pkgs.pc: environment.path takes a list of strings, not a list with a path and a string in it"

pc "a name of a package where the package goes" \
  'packages = [ "hello" ];' \
  "pkgs.pc: packages takes a list of packages, not a list with a string in it"

pc "a package where a file goes" \
  'files."hello.exe" = (import ./default.nix { }).hello;' \
  'pkgs.pc: files."hello.exe" takes a path such as ./gitconfig or { text = "..."; }, not a package'

# The expression is nova-nix's to read, and the shell leaves it as it is.
# shellcheck disable=SC2016
pc "a program of a package, which nothing would build" \
  'environment.variables.HELLO = "${(import ./default.nix { }).hello}/bin/hello.exe";' \
  "pkgs.pc: environment.variables.HELLO names a package or a file in the store, which nothing builds or keeps for it"

# The expression is nova-nix's to read, and the shell leaves it as it is.
# shellcheck disable=SC2016
pc "a file that is copied to the store by its place in a string" \
  'environment.path = [ "${./pc}" ];' \
  "pkgs.pc: environment.path names a package or a file in the store, which nothing builds or keeps for it"

pc "one value for a group of settings" \
  'theme = true;' \
  "pkgs.pc: theme takes a set, not true"

pc "two values for one setting" \
  'imports = [ { theme.dark = true; } ]; theme.dark = false;' \
  "pkgs.pc: theme.dark has one value"

pc "an import that is in no list" \
  'imports = ./work.nix;' \
  "pkgs.pc: imports takes a list of files and sets, such as [ ./work.nix ], not a path"

pc "an import that is a string" \
  'imports = [ "./work.nix" ];' \
  "pkgs.pc: imports takes a list of files and sets, such as [ ./work.nix ], not a list with a string in it"

pc "a file that imports itself, naming it" \
  'imports = [ ./tests/lib/pc-imports-itself.nix ];' \
  "tests/lib/pc-imports-itself.nix imports itself"

refuse "pkgs.pc refuses settings that are a function, naming the file" \
  'builtins.toJSON ((import ./default.nix { }).pc ./pc/default.nix)' \
  "pc/default.nix is a function, and settings are a set"

[ "$nova_nix" = --list ] && exit 0
if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
