#!/usr/bin/env bash
# What no-substitution.sh decides for each kind of record of a stage's builds,
# one case per rule.  The Mes job runs these before it lets the script judge
# its builds, since a check that passes a record it should fail is a ladder
# that takes its paths from a cache and stays green.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/no-substitution.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

readonly KAEM='stage0-pe32-kaem'
readonly MES='mes-0.28'
readonly CACHE='https://cache.example.org'
readonly KAEM_DRV="/nix/store/zyxwvsrqpnmlkjihgfdcba9876543210-$KAEM.drv"
readonly MES_DRV="/nix/store/1123456789abcdfghijklmnpqrsvwxyz-$MES.drv"
readonly MES_PATH="/nix/store/0123456789abcdfghijklmnpqrsvwxyz-$MES"
readonly MES_NARINFO_FILE='0123456789abcdfghijklmnpqrsvwxyz.narinfo'
readonly MES_NARINFO="$CACHE/$MES_NARINFO_FILE"

# record LINE...: a fresh record of these lines.
record() {
  : > "$work/record"
  local line
  for line in "$@"; do
    printf '%s\n' "$line" >> "$work/record"
  done
}

# expect LABEL STATUS TEXT: the check of the current record exits STATUS and
# prints a line holding TEXT.
expect() {
  local label=$1 want=$2 text=$3 got out
  checked=$((checked + 1))
  out=$(bash "$script" "$work/record" 2>&1)
  got=$?
  if [ "$got" = "$want" ] && printf '%s\n' "$out" | grep -qF -- "$text"; then
    printf 'ok    %s\n' "$label"
  else
    printf 'FAIL  %s: exited %s, wanted %s and a line holding %s, printed:\n' "$label" "$got" "$want" "$text"
    printf '%s\n' "$out" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

record "  [build]  $KAEM" "  [build]  $MES"
expect "builds alone pass" 0 "failed in a way nova-nix reports (2 builds)"

record "  [build]  $KAEM" "  [cached] $MES" "  [build]  $MES"
expect "a path that was already valid is no substitution" 0 "failed in a way nova-nix reports (2 builds)"

record "  [build]  $KAEM" "building $KAEM" "a builder printed [subst] in a line" "  [build]  $MES"
expect "the word in a builder's own line is not a substitution" 0 "failed in a way nova-nix reports (2 builds)"

record "building '$KAEM_DRV'..." "building '$MES_DRV'..."
expect "builds told of as each starts pass" 0 "failed in a way nova-nix reports (2 builds)"

record "building '$KAEM_DRV'..."$'\r' "building '$MES_DRV'..."$'\r'
expect "a build's line that ends in a carriage return is read" 0 "failed in a way nova-nix reports (2 builds)"

record "building '$KAEM_DRV'..." "copying path '$MES_PATH' from '$CACHE'..."
expect "a copy beside builds told of as each starts fails" 1 "copying path '$MES_PATH' from '$CACHE'..."

record "  [build]  $KAEM" "  [subst]  $MES"
expect "a substituted path fails" 1 "[subst]  $MES"
expect "a substituted path is named in the error" 1 "::error::the stage's builds took paths from a cache"

record "  [subst]  $KAEM" "  [build]  $MES" "  [subst]  gcc-4.6.4"
expect "every substituted path is named" 1 "[subst]  $KAEM"
expect "the last substituted path is named too" 1 "[subst]  gcc-4.6.4"

record "  [build]  $KAEM" "  [subst] https://cache.example.org: HTTP 500 fetching $MES.narinfo"
expect "a substituter's error line fails" 1 "https://cache.example.org: HTTP 500"

record "[build]  $KAEM" "[subst]  $MES"
expect "a line with no indent is read" 1 "[subst]  $MES"

record "  [build]  $KAEM" "copying path '$MES_PATH' from '$CACHE'..." "  [build]  $MES"
expect "a copy from a cache fails, however it ended" 1 "copying path '$MES_PATH' from '$CACHE'..."

record "  [build]  $KAEM" "copying path '$MES_PATH' from '$CACHE'..."$'\r' "  [build]  $MES"
expect "a copy's line that ends in a carriage return is read" 1 "copying path '$MES_PATH'"

record "  [build]  $KAEM" "error: unable to download '$MES_NARINFO': HTTP error 500" "  [build]  $MES"
expect "a cache whose query fails fails" 1 "error: unable to download '$MES_NARINFO'"

record "  [build]  $KAEM" "warning: unable to download '$MES_NARINFO': HTTP error 503; retrying in 312 ms (attempt 1/5)" "  [build]  $MES"
expect "a query retried fails" 1 "warning: unable to download '$MES_NARINFO'"

record "  [build]  $KAEM" "warning: ignoring substitute for '$MES_PATH' from '$CACHE', as it's not signed by any of the keys in 'trusted-public-keys'" "  [build]  $MES"
expect "an offer passed over for want of a trusted signature fails" 1 "warning: ignoring substitute for '$MES_PATH'"

record "  [build]  $KAEM" "warning: file 'nar/abc.nar.xz' does not exist in binary cache '$CACHE'" "  [build]  $MES"
expect "a NAR gone from a cache fails" 1 "warning: file 'nar/abc.nar.xz' does not exist in binary cache"

record "  [build]  $KAEM" "warning: file 'nar/abc.nar' does not exist in binary cache" "  [build]  $MES"
expect "a NAR gone from a cache in a directory fails" 1 "warning: file 'nar/abc.nar' does not exist in binary cache"

record "  [build]  $KAEM" "copying path '$MES_PATH' to 'ssh://builder'..." "  [build]  $MES"
expect "a copy to a store fails" 1 "copying path '$MES_PATH' to 'ssh://builder'..."

record "  [build]  $KAEM" "copying path '$MES_PATH' from 'ssh://a' to 'ssh://b'..." "  [build]  $MES"
expect "a copy between two stores fails" 1 "copying path '$MES_PATH' from 'ssh://a' to 'ssh://b'..."

record "  [build]  $KAEM" "error: NAR info file '$MES_NARINFO_FILE' is corrupt: expecting ':' at line 3" "  [build]  $MES"
expect "a cache whose narinfo does not read fails" 1 "error: NAR info file '$MES_NARINFO_FILE' is corrupt"

record "  [build]  $KAEM" "error: opening file \"/srv/cache/$MES_NARINFO_FILE\": Permission denied" "  [build]  $MES"
expect "a cache whose narinfo file cannot be opened fails" 1 "error: opening file \"/srv/cache/$MES_NARINFO_FILE\""

record "  [build]  $KAEM" "warning: unable to download '$CACHE/nix-cache-info': HTTP error 503; retrying in 312 ms (attempt 1/5)" "  [build]  $MES"
expect "a cache whose nix-cache-info is retried fails" 1 "warning: unable to download '$CACHE/nix-cache-info'"

record "  [build]  $KAEM" "warning: unable to download '$CACHE/nix-cache-info': Couldn't resolve host name (6) Could not resolve host: cache.example.org" "  [build]  $MES"
expect "a cache that cannot be opened fails" 1 "warning: unable to download '$CACHE/nix-cache-info': Couldn't resolve host name"

record "  [build]  $KAEM" "warning: '$CACHE' does not appear to be a binary cache" "  [build]  $MES"
expect "a cache with no nix-cache-info fails" 1 "warning: '$CACHE' does not appear to be a binary cache"

record "  [build]  $KAEM" "warning: unable to download 'https://ftp.gnu.org/gnu/mes/$MES.tar.gz': HTTP error 503; retrying in 312 ms (attempt 1/5)" "  [build]  $MES"
expect "a source's download retried is not a cache's" 0 "failed in a way nova-nix reports (2 builds)"

record "  [build]  $KAEM" "error: unable to download 'https://ftp.gnu.org/gnu/mes/$MES.tar.gz': HTTP error 404" "  [build]  $MES"
expect "a source's failed download is not a cache's" 0 "failed in a way nova-nix reports (2 builds)"

record "  [build]  $KAEM" "  copying path '$MES_PATH' from '$CACHE'..." "  [build]  $MES"
expect "a builder's indented line holding a copy's words is not a copy" 0 "failed in a way nova-nix reports (2 builds)"

record "  [build]  $KAEM" "error: a builder's own error" "a builder printed copying path '$MES_PATH' in a line" "  [build]  $MES"
expect "a builder's own lines are not a cache's" 0 "failed in a way nova-nix reports (2 builds)"

record "  [build]  $KAEM"$'\r' "  [subst]  $MES"$'\r'
expect "a line that ends in a carriage return is read" 1 "[subst]  $MES"

record "  [subst]  $MES"
expect "a record of substitutions alone fails" 1 "[subst]  $MES"

record
expect "an empty record fails" 1 "has no line of a build"

record "  [cached] $KAEM" "a line of a builder's"
expect "a record with no build in it fails" 1 "has no line of a build"

record "builder says [build] in the middle of a line"
expect "the word in a builder's own line is not a build" 1 "has no line of a build"

record "building '$MES'..." "now building '$MES_DRV'..."
expect "a builder's own words on building are not a build" 1 "has no line of a build"

rm -f "$work/record"
expect "a record that is not there fails" 1 "cannot be read"

checked=$((checked + 1))
if bash "$script" > /dev/null 2>&1; then
  printf 'FAIL  no argument fails\n'
  failures=$((failures + 1))
else
  printf 'ok    no argument fails\n'
fi

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
