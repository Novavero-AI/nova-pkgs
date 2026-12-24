#!/usr/bin/env bash
# What compare-answers.sh decides for checks that write their answer, that
# write something else and that do not build, since a check that cannot fail
# is a run that tests nothing and stays green.
#
# nova-nix and cygpath are stand-ins here, so the cases run on any system.
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/compare-answers.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checked=0
failures=0

mkdir -p "$work/bin" "$work/outputs" "$work/tests/ladder"
cd "$work" || exit 1

# A build of an attribute prints a line of its own and then the output's
# path, and fails where there is no output of that name.
cat > bin/nova-nix <<'STUB'
#!/usr/bin/env bash
if [ "$1 $2 $3" != "build tests/ladder/gcc.nix -A" ]; then
  echo "unexpected arguments: $*" >&2
  exit 1
fi
echo "building $4"
echo "$PWD/outputs/$4"
[ -e "outputs/$4" ]
STUB
cat > bin/cygpath <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$2"
STUB
chmod +x bin/nova-nix bin/cygpath
PATH=$work/bin:$PATH

# answer CHECK EXPECTED WRITTEN: a check with that answer, which writes
# WRITTEN.
answer() {
  printf '%s' "$2" > "tests/ladder/gcc-$1-answer.txt"
  printf '%s' "$3" > "outputs/$1"
}
answer hello $'Hello\nexit 0\n' $'Hello\nexit 0\n'
answer crt $'crt\n' $'crt\n'
answer changed $'Hello\nexit 0\n' $'Hello\nexit 1\n'
answer longer $'Hello\n' $'Hello\nand more\n'
answer empty $'Hello\n' ''
answer crlf $'Hello\n' $'Hello\r\n'
printf 'Hello\n' > tests/ladder/gcc-unbuilt-answer.txt
printf 'Hello\n' > outputs/unanswered

# expect STATUS LINES LABEL [ARGUMENT...]: the script exits STATUS and prints
# each of LINES, which newlines separate, whole.
expect() {
  local want=$1 lines=$2 label=$3 out got line missing=''
  shift 3
  checked=$((checked + 1))
  out=$(bash "$script" "$@" 2>&1)
  got=$?
  while IFS= read -r line; do
    printf '%s\n' "$out" | grep -qFx -- "$line" || missing="$missing [$line]"
  done <<<"$lines"
  if [ "$got" = "$want" ] && [ -z "$missing" ]; then
    printf 'ok    %s\n' "$label"
  else
    printf 'FAIL  %s: exited %s, wanted %s, without the lines:%s; printed:\n' "$label" "$got" "$want" "${missing:- none}"
    printf '%s\n' "$out" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

hello_ok='ok    hello wrote the lines of tests/ladder/gcc-hello-answer.txt'
crt_ok='ok    crt wrote the lines of tests/ladder/gcc-crt-answer.txt'
changed_error="::error::changed's lines differ from tests/ladder/gcc-changed-answer.txt:"
unbuilt_error='::error::unbuilt of tests/ladder/gcc.nix did not build'
unanswered_error='::error::unanswered has no answer to compare with: tests/ladder/gcc-unanswered-answer.txt is missing'

expect 0 "$hello_ok" "a check that writes its answer" nova-nix gcc hello
expect 0 "$hello_ok"$'\n'"$crt_ok" "two that write theirs" nova-nix gcc hello crt
expect 1 "$changed_error"$'\n''< exit 0'$'\n''> exit 1' "a line that differs is shown" nova-nix gcc changed
expect 1 '> and more' "a line past the answer" nova-nix gcc longer
expect 1 '< Hello' "an empty output" nova-nix gcc empty
expect 1 "::error::crlf's lines differ from tests/ladder/gcc-crlf-answer.txt:" \
  "a line that ends in a carriage return" nova-nix gcc crlf
expect 1 "$unbuilt_error" "a check that does not build" nova-nix gcc unbuilt
expect 1 "$unanswered_error" "a check with no answer" nova-nix gcc unanswered
expect 1 "$changed_error"$'\n'"$hello_ok" "one that differs, before one that does not" nova-nix gcc changed hello
expect 1 "$unbuilt_error"$'\n'"$hello_ok" "one that does not build, before one that passes" nova-nix gcc unbuilt hello
expect 1 "$unanswered_error"$'\n'"$hello_ok" "one with no answer, before one that passes" nova-nix gcc unanswered hello
expect 1 "$hello_ok"$'\n'"$changed_error" "one that differs, last" nova-nix gcc hello changed
expect 1 'usage: compare-answers.sh NOVA_NIX FIXTURE CHECK...' "no check named" nova-nix gcc

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
