#!/usr/bin/env bash
# Move the branch nova-pkgs-unstable to this run's commit, or make it there.
#
# The branch only moves forward.  A run whose commit is behind it leaves it
# where it is, and a commit that has diverged from it fails, since main's
# history never does that.
#
# A workflow's own token may not move a branch over a changed workflow file
# unless some branch holds that file as it is at the new commit.  main does
# while this run's commit is its newest, and may not once it has moved on, so
# GitHub refuses the move of a run that main has overtaken.  Such a run leaves
# the branch to the newer commit's run.  A refusal at main's newest commit is
# a failure, since no run comes after it.
#
# Usage: move-branch.sh
# Required environment:
#   GITHUB_REPOSITORY   the repository, as owner/name
#   GITHUB_REF_NAME     the branch this run is for, main
#   GITHUB_SHA          this run's commit
#   GH_TOKEN            a token gh writes the repository's contents with
#
# Needs gh.  Portable to bash 3.2, which is what macOS ships.
set -euo pipefail

: "${GITHUB_REPOSITORY:?}" "${GITHUB_REF_NAME:?}" "${GITHUB_SHA:?}"

readonly BRANCH=nova-pkgs-unstable

repo=repos/$GITHUB_REPOSITORY

# The commit a branch is at, or nothing where there is no such branch.
head_of() {
  gh api "$repo/git/matching-refs/heads/$1" \
    --jq ".[] | select(.ref == \"refs/heads/$1\") | .object.sha"
}

current=$(head_of "$BRANCH")
if [ -z "$current" ]; then
  gh api -X POST "$repo/git/refs" -f ref="refs/heads/$BRANCH" -f sha="$GITHUB_SHA" > /dev/null
  echo "made $BRANCH at $GITHUB_SHA"
  exit 0
fi

status=$(gh api "$repo/compare/$current...$GITHUB_SHA" --jq .status)
case $status in
  ahead) ;;
  identical)
    echo "$BRANCH is already at $GITHUB_SHA"
    exit 0
    ;;
  behind)
    echo "::notice::$BRANCH is at $current, ahead of this run's $GITHUB_SHA, and stays there"
    exit 0
    ;;
  *)
    echo "::error::$GITHUB_SHA has diverged from $BRANCH at $current ($status)" >&2
    exit 1
    ;;
esac

if said=$(gh api -X PATCH "$repo/git/refs/heads/$BRANCH" -f sha="$GITHUB_SHA" -F force=false 2>&1); then
  echo "moved $BRANCH from $current to $GITHUB_SHA"
  exit 0
fi
newest=$(head_of "$GITHUB_REF_NAME")
case $said in
  *"HTTP 403"*)
    if [ -n "$newest" ] && [ "$newest" != "$GITHUB_SHA" ]; then
      echo "::notice::GitHub does not let this run move $BRANCH from $current: $GITHUB_REF_NAME is at $newest, whose run moves it"
      exit 0
    fi
    ;;
esac
printf '%s\n' "$said" >&2
echo "::error::$BRANCH could not be moved from $current to $GITHUB_SHA" >&2
exit 1
