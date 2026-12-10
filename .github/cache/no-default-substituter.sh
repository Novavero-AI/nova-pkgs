#!/usr/bin/env bash
# State in nova-nix's machine-wide nix.conf that it has no default
# substituter, ahead of a job's first nova-nix command.
#
# A nova-nix may name a substituter by default, as upstream Nix does:
# cache.novavero.ai on Windows and cache.nixos.org on Linux and macOS.  A job
# whose builds name no substituter would then take what it builds from that
# cache, and a ladder that builds from the seed would stay green while
# building nothing from it.  A plain `substituters =` assignment replaces the
# value read so far, the default included, so an empty one leaves no
# substituter.  The machine-wide file is the weakest source nova-nix reads: the
# NIX_CONFIG that name-substituters.sh writes replaces the list, and
# --substituter adds to it, so a step that names a cache gets that cache alone.
#
# The script replaces the file, so a job that wants another machine-wide
# setting beside this one gives it here and writes the file nowhere else.
#
# Usage: no-default-substituter.sh [SETTING ...]
#   SETTING   a further line of the file, such as 'keep-failed = true'
# Optional environment:
#   NIX_CONF_DIR   the directory nova-nix reads the file from, as nova-nix
#                  reads it.  Unset or empty, the directory is %ProgramData%\nix
#                  on Windows; elsewhere it has to be given, since no job
#                  that builds runs there.
#
# Portable to bash 3.2, which is what macOS ships.  On Windows it runs in Git
# for Windows' bash, with pwsh on PATH.
set -euo pipefail

readonly CONF_FILE=nix.conf
readonly NO_DEFAULT='substituters ='

fail() {
  echo "::error::$*" >&2
  exit 1
}

# The directory nova-nix reads its machine-wide nix.conf from.  Windows names
# %ProgramData% through pwsh, which spells it as Windows does, and bash takes
# the path from there.
if [ -n "${NIX_CONF_DIR:-}" ]; then
  dir=$NIX_CONF_DIR
else
  case $OSTYPE in
    msys | cygwin)
      program_data=$(pwsh -NoProfile -Command "\$env:ProgramData" | tr -d '\r')
      [ -n "$program_data" ] || fail "pwsh named no ProgramData directory"
      dir=$(cygpath -u "$program_data")/nix
      ;;
    *) fail "NIX_CONF_DIR is unset, and $OSTYPE has no machine-wide nix.conf directory this script writes" ;;
  esac
fi

mkdir -p "$dir"
printf '%s\n' "$NO_DEFAULT" "$@" > "$dir/$CONF_FILE"

echo "wrote $dir/$CONF_FILE:"
cat "$dir/$CONF_FILE"
