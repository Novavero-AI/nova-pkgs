#!/usr/bin/env bash
# The tier classify.sh prints for lists of changed files, one case per light
# path, per rule and per edge, and what it does with a glob file it cannot
# use.  The Shell cases job runs these, so a classifier that decides wrong
# fails CI passed: a wrong light skips jobs that should have tested the
# change, and stays green.
#
# Portable to bash 3.2, which is what macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

script=$(dirname "${BASH_SOURCE[0]}")/classify.sh
checked=0
failures=0

work=$(mktemp -d "${TMPDIR:-/tmp}/classify-cases.XXXXXX") || exit 1
trap 'rm -rf "$work"' EXIT

# report WANT GOT LABEL
report() {
  checked=$((checked + 1))
  if [ "$2" = "$1" ]; then
    printf 'ok    %-8s %s\n' "$2" "$3"
  else
    printf 'FAIL  %-8s %s (expected %s)\n' "${2:-nothing}" "$3" "$1"
    failures=$((failures + 1))
  fi
}

# expect_with GLOBS WANT [PATH ...]: the tier for these changed paths, each
# ended by a NUL, under the globs in the file GLOBS.  The label quotes each
# path as the shell reads it, so a space or a newline inside one shows.
expect_with() {
  local globs=$1 want=$2 got label
  shift 2
  label="$(basename "$globs")"
  if [ $# -gt 0 ]; then label="$label $(printf '%q ' "$@")"; fi
  got=$(if [ $# -gt 0 ]; then printf '%s\0' "$@"; fi | bash "$script" "$globs" 2> /dev/null)
  report "$want" "$got" "${label% }"
}

# expect_in LOCALE WANT PATH ...: the tier under light-paths.txt for a caller
# that runs in the locale LOCALE.  A locale the system lacks is the C locale.
expect_in() {
  local locale=$1 want=$2 got label
  shift 2
  label="in $locale, $(printf '%q ' "$@")"
  got=$(printf '%s\0' "$@" | LC_ALL="$locale" bash "$script" 2> /dev/null)
  report "$want" "$got" "${label% }"
}

# expect WANT [PATH ...]: the same under light-paths.txt, the list the jobs
# use.
expect() {
  local want=$1 got label
  shift
  label="light-paths.txt"
  if [ $# -gt 0 ]; then label="$label $(printf '%q ' "$@")"; fi
  got=$(if [ $# -gt 0 ]; then printf '%s\0' "$@"; fi | bash "$script" 2> /dev/null)
  report "$want" "$got" "${label% }"
}

# A change that is documentation alone.
expect light README.md
expect light CONTRIBUTING.md NOTICE LICENSE
expect light changelog.d/seed-stdenv.md
expect light changelog.d/nested/fragment.md
expect light 'READ ME.md'
expect light docs/architecture/windows-bootstrap.md
expect light docs/architecture/windows-bootstrap-ladder.svg
expect light README.md docs/architecture/windows-bootstrap.md changelog.d/x.md

# Anything that builds, evaluates or configures is full, one case for each
# part of the repository.
expect full default.nix
expect full lib/default.nix
expect full pkgs/by-name/he/hello/package.nix
expect full pkgs/stdenv/windows/setup.sh
expect full pkgs/top-level/default.nix
expect full ci/rungs.nix
expect full ci/nova-nix.json
expect full tests/ladder/mes.nix
expect full tests/ladder/gcc-core-answer.txt
expect full .github/workflows/ci.yml
expect full .github/actions/nova-nix/action.yml
expect full .github/cache/ladder-mode.sh
expect full .github/tier/light-paths.txt
expect full .github/tier/classify.sh
expect full .github/dependabot.yml
expect full .gitattributes
expect full .editorconfig

# One file that is not light makes the whole change full, whatever comes with
# it.
expect full README.md ci/rungs.nix
expect full ci/rungs.nix README.md
expect full changelog.d/seed-stdenv.md pkgs/by-name/he/hello/package.nix
expect full docs/architecture/windows-bootstrap.md .github/workflows/ci.yml

# A path that no glob matches is full, a new one included.
expect full brand-new-file
expect full scripts/new-check.sh
expect full pkgs/new/package.nix

# A name that only resembles a light path.
expect full LICENSE.txt
expect full NOTICES
expect full changelog.dx/a.md
expect full docs
expect full docsx/a.md
expect full xdocs/a.md

# Markdown is light at the root and in docs/ alone.
expect full pkgs/README.md
expect full ci/README.md
expect full tests/README.md
expect full .github/pull_request_template.md
expect full pkgs/by-name/he/hello/README.md

# A rename arrives as both names, and the one it leaves counts: a file moved
# out of a light path is full, and so is one moved into a light path from
# another.
expect full docs/architecture/notes.md pkgs/notes.md
expect full NOTES.md pkgs/notes.md
expect full README.md pkgs/README.md
expect light README.md OVERVIEW.md
expect light docs/architecture/a.md docs/architecture/b.md
expect light changelog.d/a.md docs/a.md

# A change with no changed file at all is full: light rests on the list, and
# an empty list is also what a diff that went wrong looks like.
expect full

# A path holding a newline is one path: read by lines, it would pass for two
# documents.
expect full $'README.md\nchangelog.d/name.md'

# A name that is no ASCII, or no valid text, is read by its bytes, whatever
# locale the caller runs in.
for locale in C en_US.UTF-8; do
  expect_in "$locale" light $'docs/caf\xc3\xa9.md'
  expect_in "$locale" light $'caf\xc3\xa9.md'
  expect_in "$locale" light $'docs/\xff.md'
  expect_in "$locale" full $'pkgs/caf\xc3\xa9.nix'
  expect_in "$locale" full $'docs\xc3\xa9/a.md'
  expect_in "$locale" full $'docs/caf\xc3\xa9.md' pkgs/by-name/he/hello/package.nix
done

# A newline in a name stays on one line of the log.
log=$(printf '%s\0' $'docs/a\nb.md' | bash "$script" 2>&1 > /dev/null)
report 1 "$(printf '%s\n' "$log" | wc -l | tr -d ' ')" 'the log line of a path with a newline'

# A last path that no NUL ends is still read.
report full "$(printf 'README.md\0ci/rungs.nix' | bash "$script" 2> /dev/null)" 'a last path with no NUL'
report light "$(printf 'README.md\0docs/a.md' | bash "$script" 2> /dev/null)" 'a last path with no NUL, light'

# What a glob file's lines mean, over globs of their own: a comment and a
# blank line are skipped, * stops at a / and ** does not, a . is a dot, and a
# last line that no newline ends is read.
printf '%s\n' '# A comment, and a blank line below it.' '' '*.md' 'a/**' 'b/*.hs' 'c/d.hs' > "$work/globs"
printf '*.md' > "$work/no-newline"
expect_with "$work/globs" light README.md
expect_with "$work/globs" full x/README.md
expect_with "$work/globs" light a/b/c.txt
expect_with "$work/globs" light a/b.txt
expect_with "$work/globs" full a
expect_with "$work/globs" light b/x.hs
expect_with "$work/globs" full b/x/y.hs
expect_with "$work/globs" full b/x.hsx
expect_with "$work/globs" light c/d.hs
expect_with "$work/globs" full c/dXhs
expect_with "$work/no-newline" light README.md

# What a line that opens with ! means, over globs of their own: it excludes
# the paths it matches from those the other lines make light, a glob in it
# reads as any other, and the order of the lines does not matter.
printf '%s\n' 'src/**' 'docs/**' '!src/gen/*.hs' '!src/secret.txt' > "$work/negated"
printf '%s\n' '!src/gen/*.hs' '!src/secret.txt' 'docs/**' 'src/**' > "$work/negated-first"
printf '%s\n' '!src/gen/*.hs' 'src/**' '!src/secret.txt' 'docs/**' > "$work/negated-between"
for globs in negated negated-first negated-between; do
  expect_with "$work/$globs" light src/a.hs
  expect_with "$work/$globs" light src/gen/deeper/a.hs
  expect_with "$work/$globs" light src/gen/a.txt
  expect_with "$work/$globs" light docs/a.md
  expect_with "$work/$globs" full src/gen/a.hs
  expect_with "$work/$globs" full src/secret.txt
  expect_with "$work/$globs" full src/a.hs src/gen/a.hs
  expect_with "$work/$globs" full src/gen/a.hs src/a.hs
done
printf '%s\n' 'src/**' '!src/**' > "$work/negated-all"
printf '%s\n' 'src/**' '!src/a.hs' '!src/b.hs' > "$work/negated-twice"
expect_with "$work/negated-all" full src/a.hs
expect_with "$work/negated-twice" full src/a.hs
expect_with "$work/negated-twice" full src/b.hs
expect_with "$work/negated-twice" light src/c.hs

# outcome [ARG ...]: the tier the script prints for one path, README.md, with
# these arguments, or refused when it prints nothing and exits non-zero.
outcome() {
  local out status=0
  out=$(printf 'README.md\0' | bash "$script" "$@" 2> /dev/null) || status=$?
  if [ -z "$out" ] && [ "$status" -ne 0 ]; then echo refused; else echo "${out:-nothing}"; fi
}

# A glob file the script cannot use is refused, not read as no light path: it
# prints no tier and exits non-zero.
printf '%s\n' '# Only a comment.' '' > "$work/no-glob"
printf '%s\n' 'a[bc].hs' > "$work/bracket"
printf '%s\n' 'a?.hs' > "$work/question"
printf 'caf\xc3\xa9.hs\n' > "$work/non-ascii"
printf '%s\n' 'a b.hs' > "$work/space"
printf '%s\n' '*.md' 'a+.hs' > "$work/plus-after-good"
printf '%s\n' '*.md' '!' > "$work/bang-alone"
printf '%s\n' '!' '*.md' > "$work/bang-alone-first"
printf '%s\n' '*.md' '!a+.hs' > "$work/bang-bad-glob"
printf '%s\n' '*.md' '! a.hs' > "$work/bang-space"
printf '%s\n' '*.md' '!!a.hs' > "$work/bang-twice"
printf '%s\n' '*.md' ' !a.hs' > "$work/bang-indented"
printf '%s\n' '!*.md' '!a/**' > "$work/only-negated"
report refused "$(outcome "$work/missing")" 'a glob file that is not there'
report refused "$(outcome "$work")" 'a directory for the glob file'
report refused "$(outcome "$work/no-glob")" 'a glob file with no glob'
report refused "$(outcome "$work/bracket")" 'a glob with a bracket'
report refused "$(outcome "$work/question")" 'a glob with a question mark'
report refused "$(outcome "$work/space")" 'a glob with a space'
report refused "$(outcome "$work/non-ascii")" 'a glob with a character that is no ASCII'
report refused "$(outcome "$work/plus-after-good")" 'a refused glob after a good one'
report refused "$(outcome "$work/bang-alone")" 'a ! on a line alone'
report refused "$(outcome "$work/bang-alone-first")" 'a ! on a line alone, first'
report refused "$(outcome "$work/bang-bad-glob")" 'a ! before a glob with a character it does not translate'
report refused "$(outcome "$work/bang-space")" 'a ! and a space before the glob'
report refused "$(outcome "$work/bang-twice")" 'a ! before a !'
report refused "$(outcome "$work/bang-indented")" 'a space before the !'
report refused "$(outcome "$work/only-negated")" 'a glob file with exclusions and no glob that makes a path light'
report refused "$(outcome "$work/globs" extra)" 'two arguments'
report light "$(outcome "$work/globs")" 'a glob file that is usable'

# Each exclusion in light-paths.txt names a file git tracks, so that moving or
# renaming one does not leave the exclusion standing for nothing and the file
# under its new name light.  The list holds none now.
list=$(dirname "$script")/light-paths.txt
while IFS= read -r line || [ -n "$line" ]; do
  case $line in
    '!'*)
      tracked=$(git -C "$(dirname "$script")" ls-files -- ":(top,glob)${line#!}" 2> /dev/null)
      report yes "$(if [ -n "$tracked" ]; then echo yes; else echo no; fi)" "the exclusion ${line#!} names a tracked file"
      ;;
  esac
done < "$list"

echo "$checked cases, $failures failed"
[ "$failures" -eq 0 ]
