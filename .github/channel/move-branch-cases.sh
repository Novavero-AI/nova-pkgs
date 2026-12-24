#!/usr/bin/env bash
# Where move-branch.sh leaves nova-pkgs-unstable for each state of it and of
# main, one case per rule.  CI's Shell cases job runs them.  gh is a stand-in
# that answers from the state a case sets and records each write.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/move-branch.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

readonly RUN=1111111111111111111111111111111111111111
readonly OTHER=2222222222222222222222222222222222222222
readonly NEWER=3333333333333333333333333333333333333333
readonly REFUSED='gh: Resource not accessible by integration (HTTP 403)'

mkdir "$work/bin"
cat > "$work/bin/gh" << 'STUB'
#!/usr/bin/env bash
# UNSTABLE and MAIN are the commits the branches are at, COMPARED what GitHub
# says of the run's commit against the branch, and ANSWER the error a move
# meets.  An empty one is no branch or no error.
method=GET
if [ "$2" = -X ]; then method=$3 path=$4; else path=$2; fi
case "$method $path" in
  "GET "*/matching-refs/heads/nova-pkgs-unstable) echo "$UNSTABLE" ;;
  "GET "*/matching-refs/heads/main) echo "$MAIN" ;;
  "GET "*/compare/*) echo "$COMPARED" ;;
  "POST "*/git/refs) echo "made ${*:5}" >> "$WRITES" ;;
  "PATCH "*/git/refs/heads/nova-pkgs-unstable)
    [ -z "$ANSWER" ] || { echo "$ANSWER" >&2 && exit 1; }
    echo "moved ${*:5}" >> "$WRITES"
    ;;
  *) echo "unexpected gh $*" >&2 && exit 1 ;;
esac
STUB
chmod +x "$work/bin/gh"

# check LABEL WANT UNSTABLE COMPARED MAIN ANSWER: a run's exit status, its
# write and the kind of annotation it leaves, against WANT.
check() {
  local status=0 got
  : > "$work/writes"
  UNSTABLE=$3 COMPARED=$4 MAIN=$5 ANSWER=$6 WRITES=$work/writes PATH=$work/bin:$PATH \
    GITHUB_REPOSITORY=owner/name GITHUB_REF_NAME=main GITHUB_SHA=$RUN \
    bash "$script" > "$work/out" 2>&1 || status=$?
  got="$status $(cat "$work/writes")$(sed -nE 's/^::(notice|error)::.*/\1/p' "$work/out")"
  checked=$((checked + 1))
  if [ "$got" = "$2" ]; then
    printf 'ok    %s\n' "$1"
  else
    printf 'FAIL  %s\n' "$1"
    printf '      wanted: %s\n' "$2"
    printf '      got:    %s\n' "$got"
    sed 's/^/      /' "$work/out"
    failures=$((failures + 1))
  fi
}

moved="moved -f sha=$RUN -F force=false"
check "no branch: it is made at the run's commit" "0 made -f ref=refs/heads/nova-pkgs-unstable -f sha=$RUN" '' '' "$RUN" ''
check "a branch behind the run's commit moves to it" "0 $moved" "$OTHER" ahead "$RUN" ''
check "a run main has overtaken still moves the branch where it may" "0 $moved" "$OTHER" ahead "$NEWER" ''
check "a branch at the run's commit stays" '0 ' "$RUN" identical "$RUN" ''
check "a branch ahead of the run's commit stays" '0 notice' "$NEWER" behind "$NEWER" ''
check "a commit that diverged from the branch fails" '1 error' "$OTHER" diverged "$RUN" ''
check "refused once main has moved on: the branch is left to the newer run" '0 notice' "$OTHER" ahead "$NEWER" "$REFUSED"
check "refused at main's newest commit fails" '1 error' "$OTHER" ahead "$RUN" "$REFUSED"
check "refused where main cannot be read fails" '1 error' "$OTHER" ahead '' "$REFUSED"
check "another error fails, wherever main is" '1 error' "$OTHER" ahead "$NEWER" 'gh: Server Error (HTTP 502)'

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
