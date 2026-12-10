#!/usr/bin/env bash
# Run a command and keep what it writes to stderr: shown as it comes, as
# stderr is of a command run directly, and appended to a file for a later
# step to read.  The command's stdout and its exit status are the script's
# own, so `$(...)` and a pipe after it read what they read without it; when
# the file cannot be written, the script fails instead.
#
# The step that follows a stage's builds reads nova-nix's progress lines
# there, which nova-nix writes to stderr (no-substitution.sh).
#
# Usage: keep-stderr.sh LOG COMMAND [ARGUMENT ...]
#   LOG   the file stderr is appended to
#
# Portable to bash 3.2, which is what macOS ships.
set -euo pipefail

if [ $# -lt 2 ]; then
  echo "usage: keep-stderr.sh LOG COMMAND [ARGUMENT ...]" >&2
  exit 1
fi
log=$1
shift

# Descriptor 3 holds the script's stdout while the command's stderr goes into
# the pipe to tee, and the command's stdout is put back on it.  The pipeline
# ends only once tee has written every line, so a step after this one reads a
# whole LOG; a process substitution would leave tee running after the script
# ends.  pipefail makes the command's status the pipeline's.
{ "$@" 2>&1 1>&3 3>&- | tee -a "$log" >&2 3>&-; } 3>&1
