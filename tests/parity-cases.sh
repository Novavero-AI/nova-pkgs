#!/usr/bin/env bash
# What parity.sh decides for the two evaluators, one case per rule, with
# stand-ins for nova-nix, nix and nix-instantiate that print what the case
# gives them.  The workflow runs these before the check, since a check that
# cannot fail is a run that tests nothing and stays green.
#
# Needs jq, as parity.sh does.  Portable to bash 3.2, which is what macOS
# ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/parity.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0
mkdir "$work/bin"

# The stand-ins.  nova-nix and nix print the graph a case names, nova-nix
# and nix-instantiate print what a case gives for a fetchurl case, and each
# of nova-nix's and nix's graph commands exits the status the case gives.
cat > "$work/nova-nix" <<'STUB'
#!/usr/bin/env bash
case $1 in
  derivation)
    cat "$STUB_NOVA_GRAPH"
    exit "$STUB_NOVA_STATUS"
    ;;
  *) echo "$STUB_NOVA_EVAL" ;;
esac
STUB
cat > "$work/bin/nix" <<'STUB'
#!/usr/bin/env bash
cat "$STUB_UPSTREAM_GRAPH"
exit "$STUB_UPSTREAM_STATUS"
STUB
cat > "$work/bin/nix-instantiate" <<'STUB'
#!/usr/bin/env bash
echo "$STUB_UPSTREAM_EVAL"
STUB
chmod +x "$work/nova-nix" "$work/bin/nix" "$work/bin/nix-instantiate"

# A graph of two derivations, in the order and spacing nova-nix prints.
printf '%s' '{"derivations":{"a-x.drv":{"name":"x","env":{"out":"/nix/store/a-x"}},"b-y.drv":{"name":"y","env":{"out":"/nix/store/b-y"}}},"version":4}' > "$work/graph.json"
# The same graph, in another order of keys and pretty-printed.
jq -S -n --slurpfile graph "$work/graph.json" '$graph[0] | {version, derivations: (.derivations | to_entries | reverse | from_entries)}' > "$work/reordered.json"
jq '.derivations["b-y.drv"].env.out = "/nix/store/c-y"' "$work/graph.json" > "$work/different.json"
jq '.derivations["c-z.drv"] = {name: "z", env: {}}' "$work/graph.json" > "$work/extra.json"

# expect STATUS TEXT LABEL NOVA_GRAPH UPSTREAM_GRAPH NOVA_EVAL UPSTREAM_EVAL
# [NOVA_STATUS UPSTREAM_STATUS]: parity.sh, given a nova-nix and a nix that
# print these graphs and exit these statuses, and evaluators that print
# these values for a fetchurl case, exits STATUS and prints a line holding
# TEXT.
expect() {
  local out got
  checked=$((checked + 1))
  out=$(cd "$work" && PATH="$work/bin:$PATH" STUB_NOVA_GRAPH="$work/$4" STUB_UPSTREAM_GRAPH="$work/$5" \
    STUB_NOVA_EVAL=$6 STUB_UPSTREAM_EVAL=$7 STUB_NOVA_STATUS=${8:-0} STUB_UPSTREAM_STATUS=${9:-0} \
    bash "$script" "$work/nova-nix" 2>&1)
  got=$?
  if [ "$got" = "$1" ] && printf '%s\n' "$out" | grep -qF -- "$2"; then
    printf 'ok    %s\n' "$3"
  else
    printf 'FAIL  %s: exited %s, wanted %s and a line holding %s, printed:\n' "$3" "$got" "$1" "$2"
    printf '%s\n' "$out" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

expect 0 "all 9 checks passed" \
  "the same graph, written in another order and spacing, and a true case in both pass" \
  graph.json reordered.json true true

expect 1 '"b-y.drv"' \
  "a derivation that is not the same in both fails the graph, naming it" \
  graph.json different.json true true

expect 1 '"c-z.drv"' \
  "a derivation only upstream has fails the graph" \
  graph.json extra.json true true

expect 1 "FAIL  nova-nix could not print the graph" \
  "a nova-nix that cannot print the graph fails" \
  graph.json graph.json true true 1 0

expect 1 "FAIL  upstream Nix could not print the graph" \
  "an upstream Nix that cannot print the graph fails" \
  graph.json graph.json true true 0 1

expect 1 "FAIL  fetchurl legacy: nova-nix printed true, and upstream Nix printed false" \
  "a fetchurl case upstream finds false fails" \
  graph.json graph.json true false

expect 1 "FAIL  fetchurl legacy: nova-nix printed false, and upstream Nix printed true" \
  "a fetchurl case nova-nix finds false fails" \
  graph.json graph.json false true

if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
