#!/usr/bin/env bash
# Fail where the record of a stage's builds shows a substituter at work.
#
# The record is what keep-stderr.sh kept of the stage's `nova-nix build`
# commands.  nova-nix writes `  [build]  NAME` to stderr for each derivation
# it builds, and these lines of the caches in force, each at the start of a
# line:
#
#   - a line tagged `[subst]`, such as `  [subst]  NAME` for a derivation
#     whose outputs it substituted;
#   - `copying path 'PATH' from 'URL'...`, or with `to 'URL'` or both, as
#     each copy of a path starts, whatever comes of it, and after it
#     `warning: file 'FILE' does not exist in binary cache...` for a NAR the
#     cache no longer holds;
#   - an `error:` line that names a narinfo's file in quotes, such as
#     `error: unable to download 'URL/HASH.narinfo': ...` or `error: NAR
#     info file 'HASH.narinfo' is corrupt: ...`, for a cache whose query
#     fails, and `warning: unable to download 'URL/HASH.narinfo': ...` for
#     each retry of that download;
#   - `warning: unable to download 'URL/nix-cache-info': ...`, for each
#     retry and for the failure that drops the cache, or `warning: 'URL'
#     does not appear to be a binary cache`, for a cache it cannot open;
#   - `warning: ignoring substitute for 'PATH' from 'URL', ...` for an offer
#     no trusted key signed.
#
# A cache that lacks a path, or whose narinfo names another path, prints
# nothing, nor does a query that fails in words naming no narinfo, as one
# whose narinfo holds a store path or a signature that does not read.  So
# the check shows that nothing was taken from a cache, and that no cache the
# builds asked offered a path or failed in a way nova-nix reports, which is
# what a stage built from the seed has to show: it names no cache for these
# commands, so such a line means a substituter that no step named was in
# force, a default one above all, and the ladder would stay green while it
# took its paths from there.  Each such line is printed, and the script
# fails.  A download of a source that fails or is retried writes a line of
# the same shape, which names the source's URL, neither a narinfo nor a
# nix-cache-info, and is not a cache's; a builder's own lines do not start
# as these do, whatever they hold.
#
# A stage builds paths, so a record with no `[build]` line is not the stage's
# build output: the builds were not recorded, or nova-nix no longer writes
# what this script reads.  Either way the record shows nothing, and the script
# fails rather than pass it.
#
# Usage: no-substitution.sh LOG
#   LOG   the record of the stage's builds
#
# Portable to bash 3.2, which is what macOS ships.
set -euo pipefail

log=${1:?the record of the builds of a stage}

# A line nova-nix writes starts with its tag, after the indent it gives a
# derivation's line, or with upstream Nix's words, and may end in the
# carriage return of Windows' text mode.
readonly SUBST_LINE='^[[:space:]]*\[subst\]'
readonly COPY_LINE="^copying path '"
readonly GONE_LINE="^warning: file '[^']*' does not exist in binary cache"
readonly NARINFO_LINE="^error: .*['\"][^'\"]*\.narinfo['\"]"
readonly DOWNLOAD_LINE="^(error|warning): unable to download '[^']*(\.narinfo|/nix-cache-info)'"
readonly NOT_A_CACHE_LINE="^warning: '[^']*' does not appear to be a binary cache"
readonly UNSIGNED_LINE="^warning: ignoring substitute for '"
readonly CACHE_LINE="$SUBST_LINE|$COPY_LINE|$GONE_LINE|$NARINFO_LINE|$DOWNLOAD_LINE|$NOT_A_CACHE_LINE|$UNSIGNED_LINE"
readonly BUILD_LINE='^[[:space:]]*\[build\]'

fail() {
  echo "::error::$*" >&2
  exit 1
}

[ -r "$log" ] || fail "$log, the record of the stage's builds, cannot be read"

if grep -q -E "$CACHE_LINE" "$log"; then
  grep -E "$CACHE_LINE" "$log" >&2
  fail "the stage's builds took paths from a cache, or a cache they asked offered one or failed, as the lines above say, though the stage names no cache for its builds"
fi

grep -q -E "$BUILD_LINE" "$log" ||
  fail "$log has no [build] line, so it is not the output of the stage's builds"

echo "the stage's builds took nothing from a cache, and no cache they asked offered a path or failed in a way nova-nix reports ($(grep -c -E "$BUILD_LINE" "$log") builds)"
