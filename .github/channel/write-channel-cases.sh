#!/usr/bin/env bash
# What write-channel.sh writes for each state of the two branches, one case
# per rule.  CI's Shell cases job runs them, since a run that writes a file it
# should leave alone, or leaves one it should write, stays green.  gh and
# nova-nix are stand-ins: gh answers from the state a case sets and records
# each write, and nova-nix says one sha256 and one set of packages.
#
# Needs git and jq.  Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/write-channel.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

readonly RUN=1111111111111111111111111111111111111111
readonly OTHER=2222222222222222222222222222222222222222
readonly FILE=nova-pkgs-unstable.json
export SAID=sha256-puTQD1nKRp7mKc3aYhf2pKgJvB6XFnPCZx4Ooa+RykU=

mkdir "$work/bin"
cat > "$work/bin/gh" << 'STUB'
#!/usr/bin/env bash
# The state is $STATE: unstable and channels, the commit each branch is at,
# and blob, the blob channels holds as the file.  A missing one is no branch
# or no file.  Each write is a line of $STATE/writes, and what it sent is kept.
method=GET
if [ "$2" = -X ]; then method=$3 path=$4; else path=$2; fi
said() { cat "$STATE/$1" 2> /dev/null || true; }
case "$method $path" in
  "GET "*/matching-refs/heads/nova-pkgs-unstable) said unstable ;;
  "GET "*/matching-refs/heads/channels) said channels ;;
  "GET "*/git/trees/*) said blob ;;
  "POST "*/git/trees)
    cat > "$STATE/tree.json"
    echo tree
    ;;
  "POST "*/git/commits)
    cat > "$STATE/commit.json"
    echo commit
    ;;
  "POST "*/git/refs) echo "ref ${*:5}" >> "$STATE/writes" ;;
  "PUT "*/contents/*)
    echo "put ${path##*/}" >> "$STATE/writes"
    printf '%s\n' "${@:5}" > "$STATE/put"
    ;;
  *) echo "unexpected gh $*" >&2 && exit 1 ;;
esac
STUB
cat > "$work/bin/nova-nix" << 'STUB'
#!/usr/bin/env bash
expression=${*: -1}
# A fetch leaves a read-only tree in the store, as a real one does.
store=$3
if [ ! -d "$store" ]; then
  mkdir -p "$store/source" && : > "$store/source/file" && chmod -R a-w "$store/source"
  echo "$store" >> "$STATE/stores"
fi
case $expression in
  *AAAAAAAAAAAA*)
    [ -z "${NO_ANSWER:-}" ] || { echo "error: unable to download" >&2 && exit 1; }
    echo "error: NAR hash mismatch in input 'x', expected 'sha256-AAAA=' but got '$SAID'" >&2
    exit 1
    ;;
  *fetchTarball*) echo '"/nix/store/x-source"' ;;
  *) printf '{"version":1,"sha256":"%s","packages":{}}\n' "$SAID" ;;
esac
STUB
chmod +x "$work/bin/gh" "$work/bin/nova-nix"

# state NAME [UNSTABLE [CHANNELS [BLOB]]]: a fresh state, an empty value
# standing for none.
state() {
  export STATE=$work/$1
  mkdir "$STATE"
  : > "$STATE/writes"
  [ -z "${2:-}" ] || echo "$2" > "$STATE/unstable"
  [ -z "${3:-}" ] || echo "$3" > "$STATE/channels"
  [ -z "${4:-}" ] || echo "$4" > "$STATE/blob"
}

run() {
  STATE=$STATE PATH=$work/bin:$PATH GITHUB_REPOSITORY=owner/name GITHUB_SHA=$RUN \
    bash "$script" "$work/bin/nova-nix" > "$STATE/out" 2>&1
}

# report LABEL WANT GOT
report() {
  checked=$((checked + 1))
  if [ "$3" = "$2" ]; then
    printf 'ok    %s\n' "$1"
  else
    printf 'FAIL  %s\n' "$1"
    printf '      wanted: %s\n' "$2"
    printf '      got:    %s\n' "$3"
    failures=$((failures + 1))
  fi
}

# outcome: the exit status of a run, and its writes joined by a slash.
outcome() {
  local status=0
  run || status=$?
  printf '%s %s' "$status" "$(tr '\n' '/' < "$STATE/writes")"
}

state first "$RUN"
report "no channels branch: it is made" '0 ref -f ref=refs/heads/channels -f sha=commit/' "$(outcome)"
report "its commit has no parent" '[]' "$(jq -c .parents "$STATE/commit.json")"
report "its tree holds the file alone" "$FILE" "$(jq -r '[.tree[].path] | join(" ")' "$STATE/tree.json")"
report "the file holds the sha256 nova-nix says" "$SAID" "$(jq -r '.tree[0].content | fromjson | .sha256' "$STATE/tree.json")"
jq -j '.tree[0].content' "$STATE/tree.json" > "$work/written"
blob=$(git hash-object --no-filters "$work/written")

report "the store it fetched into is removed" no "$([ -e "$(head -n 1 "$STATE/stores")" ] && echo yes || echo no)"

state same "$RUN" "$OTHER" "$blob"
report "a file that says the same is left alone" '0 ' "$(outcome)"

state differs "$RUN" "$OTHER" "$OTHER"
report "a file that differs is written" "0 put $FILE/" "$(outcome)"
report "the write names the blob it replaces" "sha=$OTHER" "$(grep '^sha=' "$STATE/put")"
report "the write is to the channels branch" 'branch=channels' "$(grep '^branch=' "$STATE/put")"

state missing "$RUN" "$OTHER"
report "a branch without the file gets it" "0 put $FILE/" "$(outcome)"
report "a new file replaces no blob" '' "$(grep '^sha=' "$STATE/put")"

state behind "$OTHER" "$OTHER" "$OTHER"
report "nova-pkgs-unstable at another commit: nothing is written" '0 ' "$(outcome)"

state unknown "$RUN"
report "no sha256 from nova-nix fails and writes nothing" '1 ' "$(NO_ANSWER=1 outcome)"

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
