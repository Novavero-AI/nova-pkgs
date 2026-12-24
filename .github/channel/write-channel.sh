#!/usr/bin/env bash
# Write nova-pkgs-unstable.json on the branch channels: the revision
# nova-pkgs-unstable is at, the sha256 builtins.fetchTarball takes for that
# revision's archive, the versions of the compilers ci/compilers.nix gives, and
# the packages ci/channel.nix lists.  The branch holds nothing else.
#
# The file is written only while nova-pkgs-unstable is at this run's commit,
# whose checkout the packages are read from: a run that finds the branch ahead
# of it writes nothing, and a newer run has written or will write it.  A file
# that already says the same is left alone.
#
# Usage: write-channel.sh NOVA_NIX, from the repository root
#   NOVA_NIX   the nova-nix executable
# Required environment:
#   GITHUB_REPOSITORY   the repository, as owner/name
#   GITHUB_SHA          this run's commit, which is checked out
#   GH_TOKEN            a token gh writes the repository's contents with
#
# Needs gh, git and jq.  Portable to bash 3.2, which is what macOS ships.
set -euo pipefail

nova_nix=${1:?the nova-nix executable}
: "${GITHUB_REPOSITORY:?}" "${GITHUB_SHA:?}"

readonly CHANNEL=nova-pkgs-unstable
readonly FILE=$CHANNEL.json
readonly FILE_BRANCH=channels
readonly FORMAT_VERSION=1
# A sha256 no archive has, which makes fetchTarball say the one it has.
readonly NO_HASH=sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=

repo=repos/$GITHUB_REPOSITORY

# The commit a branch is at, or nothing where there is no such branch.
head_of() {
  gh api "$repo/git/matching-refs/heads/$1" \
    --jq ".[] | select(.ref == \"refs/heads/$1\") | .object.sha"
}

current=$(head_of "$CHANNEL")
if [ "$current" != "$GITHUB_SHA" ]; then
  echo "$CHANNEL is at $current, not this run's $GITHUB_SHA: $FILE stays as it is"
  exit 0
fi

work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/channel.XXXXXX")
# A store's paths are read-only, which rm cannot remove.
trap 'chmod -R u+w "$work" && rm -rf "$work"' EXIT

evaluate() {
  "$nova_nix" eval --store "$work/store" --strict "$@"
}

url=https://github.com/$GITHUB_REPOSITORY/archive/$GITHUB_SHA.tar.gz
tarball() {
  printf 'builtins.fetchTarball { url = "%s"; sha256 = "%s"; }' "$url" "$1"
}

if said=$(evaluate --expr "$(tarball "$NO_HASH")" 2>&1); then
  echo "::error::fetchTarball accepted a sha256 that no archive has" >&2
  exit 1
fi
sha256=$(printf '%s\n' "$said" | sed -nE "s/.*NAR hash mismatch .* but got '(sha256-[A-Za-z0-9+\/]{43}=)'.*/\1/p")
if [ -z "$sha256" ]; then
  printf '%s\n' "$said" >&2
  echo "::error::nova-nix did not say the sha256 of $url" >&2
  exit 1
fi
evaluate --expr "$(tarball "$sha256")" > /dev/null

evaluate --json --expr "{
  version = $FORMAT_VERSION;
  channel = \"$CHANNEL\";
  revision = \"$GITHUB_SHA\";
  sha256 = \"$sha256\";
  compilers = import ./ci/compilers.nix { };
  packages = import ./ci/channel.nix { };
}" > "$work/evaluated.json"
jq -S . "$work/evaluated.json" > "$work/$FILE"

message="Channels: $CHANNEL at $GITHUB_SHA"
head=$(head_of "$FILE_BRANCH")

# The contents API cannot make a branch, so the first run makes it from a
# commit that has no parent and holds the file alone.
if [ -z "$head" ]; then
  tree=$(jq -n --arg path "$FILE" --rawfile content "$work/$FILE" \
    '{tree: [{path: $path, mode: "100644", type: "blob", content: $content}]}' |
    gh api -X POST "$repo/git/trees" --input - --jq .sha)
  commit=$(jq -n --arg message "$message" --arg tree "$tree" \
    '{message: $message, tree: $tree, parents: []}' |
    gh api -X POST "$repo/git/commits" --input - --jq .sha)
  gh api -X POST "$repo/git/refs" -f ref="refs/heads/$FILE_BRANCH" -f sha="$commit" > /dev/null
  echo "made $FILE_BRANCH with $FILE at $GITHUB_SHA"
  exit 0
fi

# The blob the branch holds under the file's name, if any.
old=$(gh api "$repo/git/trees/$head" --jq ".tree[] | select(.path == \"$FILE\") | .sha")
if [ "$old" = "$(git hash-object --no-filters "$work/$FILE")" ]; then
  echo "$FILE already says this"
  exit 0
fi

# The API takes the blob a write replaces, and none for a new file.
replaced=()
if [ -n "$old" ]; then replaced=(-f sha="$old"); fi
gh api -X PUT "$repo/contents/$FILE" -f message="$message" -f branch="$FILE_BRANCH" \
  -f content="$(base64 < "$work/$FILE" | tr -d '\n')" ${replaced[@]+"${replaced[@]}"} > /dev/null
echo "wrote $FILE at $GITHUB_SHA"
