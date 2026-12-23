#!/usr/bin/env bash
# Realise a stage's rungs of the seed ladder with a cache as a substituter,
# and fail if a rung the cache holds was built all the same.
#
# The cache is the public one or a stage's handoff
# (.github/cache/handoff-serve.sh).  From the public cache, a rung whose
# derivation a change leaves alone has the store path an earlier push to
# main published, so it is downloaded.  One the change alters has a store
# path the cache lacks, so it builds.  A stage's handoff holds every rung
# of that stage, so a rung it lacks fails.  A job that builds with a
# stage's rungs but not the stage itself, such as Hello's on the native
# toolchain, cannot build a rung that takes hours, so a rung it lacks
# leaves that job's work to the ladder.  A cache that answers and cannot
# be used looks like a rung it lacks: nova-nix passes over a narinfo no
# trusted key signs, or one whose archive is gone, and builds, as upstream
# does.  The job would stay green while every run built the ladder from the
# seed.  So each rung's narinfo is asked for here, and a rung the cache
# holds has to arrive without being built.
#
# The rungs the cache holds are realised first, ahead of any build.  Reached
# first as the input of a rung that is building, one that could not be
# substituted would be built there, among the lines of a build that is
# expected, and would be valid by its own turn.
#
# The caller names the cache: NIX_CONFIG, which the job sets for every step
# after this one too, so what is checked is the configuration those steps
# run under.  They find each rung valid and build none.
#
# ci/rungs.nix lists each stage's rungs.
#
# Usage: substitute-rungs.sh NOVA_NIX STAGE LACKING
#   NOVA_NIX   the nova-nix executable
#   STAGE      the stage whose rungs to realise, an attribute of rungs.nix
#   LACKING    what a rung the cache lacks is: build, one the change alters,
#              built after the held ones; fail, a rung missing from a cache
#              that holds the stage whole; defer, one the change alters,
#              which the seed ladder builds and publishes from main: then no
#              rung is realised and held=false goes to GITHUB_OUTPUT, and
#              with none lacking, held=true goes there and every rung is
#              realised as with fail
# Required environment:
#   CACHE_URL    the cache's address, for the narinfo queries
#   NIX_CONFIG   nix.conf settings naming the cache as a substituter and the
#                key it signs with
#   GITHUB_OUTPUT  with defer, the file a step's outputs are appended to
#
# Portable to bash 3.2, which is what macOS ships.
set -euo pipefail

nova_nix=${1:?the nova-nix executable}
stage=${2:?the stage whose rungs to realise}
lacking=${3:?what a rung the cache lacks is, build, fail or defer}
: "${CACHE_URL:?}" "${NIX_CONFIG:?}"
case $lacking in
  build | fail) ;;
  defer) : "${GITHUB_OUTPUT:?}" ;;
  *)
    echo "::error::LACKING is build, fail or defer, not $lacking" >&2
    exit 1
    ;;
esac

readonly PACKAGES='import ./default.nix { }'
readonly RUNGS="(import ./ci/rungs.nix).$stage"
# The hash part of a store path: 32 characters of Nix's base-32 alphabet,
# which has no e, o, t or u.
readonly HASH_PATTERN='^[0-9a-df-np-sv-z]{32}$'
# A narinfo is a few hundred bytes.  curl retries a query that timed out or
# met a 5xx.
readonly QUERY_SECONDS=30
readonly QUERY_RETRIES=3

fail() {
  echo "::error::$*" >&2
  exit 1
}

# What `nova-nix eval` prints for an expression, less a string's quotes and
# the carriage return the executable ends a line with on Windows.
evaluate() {
  "$nova_nix" eval --expr "$1" | tr -d '"\r'
}

# shellcheck source=.github/cache/realised-lines.sh
source .github/cache/realised-lines.sh

log=$(mktemp)
trap 'rm -f "$log"' EXIT

# realise ATTR OUT: build a rung, given its out path, and set `realised` to
# how it came to be valid.  The build's stdout is the out path.  Its stderr is
# the builders' output and a line for each path built or taken from a cache:
# shown as it comes, and kept to be read.  A rung that was valid already may
# get no line, so whether the store holds it is asked first.
realise() {
  local attr=$1 out=$2 start=$SECONDS present
  present=$(evaluate "builtins.pathExists \"$out\"")
  "$nova_nix" build . -A "$attr" 2>&1 > /dev/null | tee "$log" >&2
  if grep -q -E "$BUILD_LINE" "$log"; then
    realised=built
  elif grep -q -E "$SUBST_LINE" "$log"; then
    realised=substituted
  elif [ "$present" = true ]; then
    realised='already valid'
  else
    fail "$attr: nova-nix did not say how it was realised, so this script no longer reads its output"
  fi
  echo "== $attr: $realised in $((SECONDS - start)) s"
}

count=$(evaluate "builtins.length ($RUNGS)")
# An empty list would pass having checked nothing.
[ "$count" -gt 0 ] || fail "rungs.nix lists no rung for the $stage stage"
# The rungs the cache holds and those it lacks, each as ATTR=OUT preceded by a
# space: an attribute path has neither a space nor an =, and a store path has
# no space.  The names of those it lacks are kept too, for the notice.
held=
held_count=0
lacked=
lacked_names=

for ((index = 0; index < count; index++)); do
  attr=$(evaluate "builtins.elemAt ($RUNGS) $index")
  out=$(evaluate "($PACKAGES).$attr.outPath")
  name=${out##*/}
  hash=${name%%-*}
  # A hash misread here would name a narinfo the cache lacks, and the rung
  # would pass for one the change alters.
  [[ $hash =~ $HASH_PATTERN ]] || fail "$attr: no store path hash in $out"

  narinfo="$CACHE_URL/$hash.narinfo"
  status=$(curl --silent --show-error --max-time "$QUERY_SECONDS" --retry "$QUERY_RETRIES" \
    --output /dev/null --write-out '%{http_code}' "$narinfo") || fail "$attr: could not ask for $narinfo"
  # Only a 404 says the cache lacks the path.  Any other answer is a cache
  # that cannot be asked, and taking it for a miss would build the rung.
  case $status in
    200)
      echo "== $attr: held by the cache"
      held="$held $attr=$out"
      held_count=$((held_count + 1))
      ;;
    404)
      [ "$lacking" != fail ] || fail "$attr: $narinfo is not there, and the cache holds the $stage stage whole"
      echo "== $attr: not held by the cache"
      lacked="$lacked $attr=$out"
      lacked_names="$lacked_names $attr"
      ;;
    *) fail "$attr: $narinfo answered $status" ;;
  esac
done
echo "the cache holds $held_count of the $stage stage's $count rungs"

if [ "$lacking" = defer ]; then
  if [ -n "$lacked" ]; then
    echo "::notice::the cache lacks the $stage stage's${lacked_names} as this package set and this nova-nix make them: nova-pkgs' seed ladder publishes them from main once it builds them, which it does with the nova-nix its pin names, so a change of nova-nix gets there when the pin moves to it; this job leaves what needs them undone"
    echo "held=false" >> "$GITHUB_OUTPUT"
    exit 0
  fi
  echo "held=true" >> "$GITHUB_OUTPUT"
fi

for entry in $held; do
  attr=${entry%%=*}
  out=${entry#*=}
  realise "$attr" "$out"
  [ "$realised" != built ] || fail "$attr was built, and $CACHE_URL holds it as $out"
done

for entry in $lacked; do
  realise "${entry%%=*}" "${entry#*=}"
done
