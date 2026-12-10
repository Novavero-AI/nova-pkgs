#!/usr/bin/env bash
# Fail where the record of a stage's builds shows a substituter at work.
#
# The record is what keep-stderr.sh kept of the stage's `nova-nix build`
# commands.  nova-nix writes `  [subst]  NAME` to stderr for each path it
# substitutes, a `[subst]` line for a cache's offer it passes over or a cache
# that fails, and `  [build]  NAME` for each path it builds; a cache that
# lacks a path prints nothing.  The check therefore shows that nothing was
# taken from a cache, which is what a stage built from the seed has to show:
# it names no cache for these commands, so a `[subst]` line means a
# substituter that no step named was in force, a default one above all, and
# the ladder would stay green while it took its paths from there.  Each such
# line is printed, and the script fails.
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

# A line nova-nix writes starts with its tag, after the indent it gives every
# line, and may end in the carriage return of Windows' text mode.
readonly SUBST_LINE='^[[:space:]]*\[subst\]'
readonly BUILD_LINE='^[[:space:]]*\[build\]'

fail() {
  echo "::error::$*" >&2
  exit 1
}

[ -r "$log" ] || fail "$log, the record of the stage's builds, cannot be read"

if grep -q -E "$SUBST_LINE" "$log"; then
  grep -E "$SUBST_LINE" "$log" >&2
  fail "the stage's builds took the paths above from a cache, or asked one for them, though the stage names no cache for its builds"
fi

grep -q -E "$BUILD_LINE" "$log" ||
  fail "$log has no [build] line, so it is not the output of the stage's builds"

echo "the stage's builds substituted nothing: $(grep -c -E "$BUILD_LINE" "$log") builds, no [subst] line"
