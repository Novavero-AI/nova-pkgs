# shellcheck shell=bash
# What makeBinaryWrapper's wrappers do, run by tests/ladder/stdenv.nix's
# wrappers as its build phase, so a check that fails fails the build.  show.c
# prints what it was started with, and start.c starts a program as cmake does.

failures=0
# is WHAT EXPECTED GOT
is() {
  if [[ $2 == "$3" ]]; then
    echo "ok    $1"
  else
    printf 'FAIL  %s\n  expected: %q\n  got:      %q\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}
# Standard output without the carriage returns text mode writes.
of() { "$@" | tr -d '\r'; }

mkdir -p bin work
gcc -municode -o bin/show.exe show.c
gcc -o bin/start.exe start.c
bin=$PWD/bin
show=$bin/show.exe

# --- arguments ---
makeWrapper "$show" "$bin/plain.exe"
is "a command line reaches the program as it is" \
  "$(of "$bin/start.exe" run "$show" command-lines)" \
  "$(of "$bin/start.exe" run "$bin/plain.exe" command-lines)"

flags=('' 'a b' 'say "hi"' 'back\slash' 'ends in \' 'a b\' 'q\"' 'tab	x' '%PATH%' '*.c' $'gr\xc3\xbc\xc3\x9fe \xe6\x97\xa5\xe6\x9c\xac' '??/x')
options=() expected=
for flag in "${flags[@]}"; do
  options+=(--add-flag "$flag")
  expected+="[$flag]"$'\n'
done
makeWrapper "$show" "$bin/flags.exe" "${options[@]}" --add-flags ' one  two ' --append-flag 'last one' --append-flags 'x y'
is "the wrapper's flags are around the caller's, each as it was given" \
  "$expected"$'[one]\n[two]\n[mine]\n[its own]\n[last one]\n[x]\n[y]' \
  "$(of "$bin/flags.exe" mine 'its own')"

# --- the name ---
makeWrapper "$show" "$bin/argv0.exe" --argv0 'other name'
is "--argv0 names the program" "name [other name]" "$(of "$bin/argv0.exe" name)"
is "the program is named by its path" "name [$show]" "$(of "$bin/plain.exe" name)"
makeWrapper "$show" "$bin/inherit.exe" --inherit-argv0
is "--inherit-argv0 keeps the wrapper's name" "name [$bin/inherit.exe]" \
  "$(of "$bin/inherit.exe" name | tr '\\' /)"

# --- references ---
# nova-nix finds what an output refers to by scanning its bytes for store
# paths, so the wrapper holds what it starts as plain text too.
# holds WHAT WRAPPER TEXT
holds() {
  if grep -qaF -- "$3" "$2"; then got=yes; else got=no; fi
  is "$1" yes "$got"
}
holds "the program's path is in the wrapper as plain text" "$bin/plain.exe" "$show"
holds "a flag is in the wrapper as plain text" "$bin/flags.exe" "last one"

# --- the environment and the directory ---
value=$'a "value" \\ of \xc3\xbc'
makeWrapper "$show" "$bin/env.exe" \
  --set SET "$value" --set-default DEFAULT mine --set-default EMPTY mine --unset GONE \
  --prefix FRONT ';' first --suffix BACK ';' last --chdir "$PWD/work"
export SET=old DEFAULT=theirs EMPTY='' GONE=there FRONT=x BACK=x KEPT=kept
is "--set" "[$value]" "$(of "$bin/env.exe" env SET)"
is "--set-default leaves a variable that is set" '[theirs]' "$(of "$bin/env.exe" env DEFAULT)"
is "--unset" unset "$(of "$bin/env.exe" env GONE)"
is "--prefix" '[first;x]' "$(of "$bin/env.exe" env FRONT)"
is "--suffix" '[x;last]' "$(of "$bin/env.exe" env BACK)"
is "any other variable is kept" '[kept]' "$(of "$bin/env.exe" env KEPT)"
unset DEFAULT FRONT BACK
is "--set-default sets a variable that is not" '[mine]' "$(of "$bin/env.exe" env DEFAULT)"
is "--prefix of a variable that is not set" '[first]' "$(of "$bin/env.exe" env FRONT)"
is "--suffix of a variable that is not set" '[last]' "$(of "$bin/env.exe" env BACK)"
is "--chdir" "directory [$PWD/work]" "$(of "$bin/env.exe" directory | tr '\\' /)"

# --- standard handles and exit codes ---
is "standard input and output pass through" $'one\ntwo' "$(printf 'one\ntwo\n' | "$bin/plain.exe" stdin)"
printf ' exit 0\n exit 3\n exit 255\n exit 0xC0000005\n' > codes
is "the exit code is the program's, all 32 bits of it" \
  $'exit code 0\nexit code 3\nexit code 255\nexit code 3221225477' \
  "$(of "$bin/start.exe" run "$bin/plain.exe" codes)"

# --- long command lines ---
printf -v long '%*s' 30000 ''
long=${long// /x}
is "a command line of 30000 characters" 30000 "$(of "$bin/plain.exe" length "$long")"
printf -v long '%*s' 32600 ''
long=${long// /x}
printf ' length %s\n' "$long" > long
makeWrapper "$show" "$bin/long.exe" --append-flag "${long:0:1000}"
got=$(of "$bin/start.exe" run "$bin/long.exe" long 2> long.err)
is "one that the flags make too long is refused" "exit code 127" "$got"
is "and the wrapper says why" 1 "$(grep -c 'longer than the 32766 characters' long.err)"

# --- ending ---
is "a wrapper that is killed takes the program with it" "the program ended with its wrapper" \
  "$(of "$bin/start.exe" kill "$bin/plain.exe" started)"
cp "$show" "$bin/gone.exe"
makeWrapper "$bin/gone.exe" "$bin/missing.exe"
rm "$bin/gone.exe"
code=0
"$bin/missing.exe" 2> missing.err || code=$?
is "a program that is not there" 127 "$code"
is "and the wrapper names it" 1 "$(grep -c 'gone.exe: cannot start it: Windows error 2' missing.err)"

# --- wrapProgram ---
cp "$show" "$bin/tool.exe"
wrapProgram "$bin/tool.exe" --add-flag wrapped
is "wrapProgram" $'[wrapped]\n[x]' "$(of "$bin/tool.exe" x)"
wrapProgram "$bin/tool.exe" --add-flag twice
is "wrapProgram again" $'[wrapped]\n[twice]\n[x]' "$(of "$bin/tool.exe" x)"

# --- what is refused ---
refused() {
  local what=$1 message=$2
  shift 2
  if makeWrapper "$@" 2> refused.err; then
    is "$what is refused" refused made
  else
    is "$what is refused" 1 "$(grep -c -- "$message" refused.err)"
  fi
}
printf '#!/bin/sh\n' > bin/script
refused "a script" 'no program Windows can start' "$bin/script" "$bin/no.exe"
refused "a wrapper not named .exe" 'not named .exe' "$show" "$bin/no"
refused "an unknown argument" 'unknown argument --run' "$show" "$bin/no.exe" --run x
refused "a missing value" '--set takes 2' "$show" "$bin/no.exe" --set X
refused "a variable's name with =" 'no name of a variable' "$show" "$bin/no.exe" --set A=B x

# --- the image ---
makeWrapper "$show" "$bin/again.exe"
is "a wrapper made twice is the same" "$(sha256sum < "$bin/plain.exe")" "$(sha256sum < "$bin/again.exe")"

((failures == 0)) || { echo "$failures checks failed" >&2; exit 1; }
