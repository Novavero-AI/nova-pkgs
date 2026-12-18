#!/usr/bin/env bash
# What the two stdenvs copy into an output as the source's license files, one
# case per rule: the seed stdenv's installLicenseFiles, which seed/setup.sh
# defines for busybox's sh, and the package set's stdenv's hook,
# setup-hooks/license-files.sh, which bash runs.  Each case builds a source
# directory, runs both over it and compares what they install with the
# expected files, so that the two do not drift apart and a package's output
# does not lose its license text unnoticed.
#
# The seed stdenv's function runs under sh, which is dash on the CI runner and
# bash on macOS.  The hook needs bash 4.4 or later, for ${var,,} and
# inherit_errexit, so not the bash 3.2 macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
seed=$root/pkgs/stdenv/windows/seed/setup.sh
hook=$root/pkgs/stdenv/windows/setup-hooks/license-files.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# What a package sets is its own: none of it may come from the environment
# this runs in.
unset pname licenseDirectory

# The options the stdenv's bash runs a build under.
hook_shell=("$BASH" -eu -o pipefail -O nullglob -O inherit_errexit)
checked=0
failures=0

# The seed's function, lifted out of the script, which runs the whole build
# when it is sourced.
seed_function=$work/seed-function.sh
sed -n '/^installLicenseFiles() {$/,/^}$/p' "$seed" > "$seed_function"
if [ ! -s "$seed_function" ]; then
  printf 'FAIL  %s defines no installLicenseFiles\n' "$seed"
  exit 1
fi

# tree FILE...: a source directory holding each FILE, a name ending in a
# slash being a directory with a file inside it and NAME->TARGET a link to
# TARGET, and the directory's name.
tree() {
  local source=$work/source entry
  rm -rf "$source"
  mkdir -p "$source"
  for entry in "$@"; do
    case $entry in
      *'->'*) ln -s "${entry#*->}" "$source/${entry%%->*}" ;;
      */) mkdir -p "$source/$entry" && echo text > "$source/$entry/inner.txt" ;;
      */*) mkdir -p "$source/${entry%/*}" && echo text > "$source/$entry" ;;
      *) echo text > "$source/$entry" ;;
    esac
  done
  printf '%s\n' "$source"
}

# install STDENV SOURCE OUTPUT: STDENV installs the license files of the
# source directory into OUTPUT, as it does after a build whose source root is
# SOURCE and whose prefix is OUTPUT.  The seed's function runs under the -e
# its script sets, and the hook under the options of the stdenv's bash.  The
# hook has four builds, which differ in what the unpack and the phases after
# it do:
#   hook                              the unpack sets sourceRoot, and the
#                                     fixup runs where the unpack left off
#   hook-after-leaving                the same, but a build phase has moved
#                                     to another directory before the fixup
#   hook-unpack-without-source-root   a package's own unpack phase runs the
#                                     unpack hooks without setting sourceRoot,
#                                     in the directory the source is in
#   hook-without-unpack               no unpack hook runs, so there is no
#                                     source, in a directory that holds a
#                                     license file all the same
install() {
  case $1 in
    seed)
      # The script is the child shell's, so the single quotes keep this one
      # from expanding it.
      # shellcheck disable=SC2016
      sh -e -c '. "$1"; licenseSourceRoot=$2 prefix=$3 name=pkg-1.0; installLicenseFiles' sh \
        "$seed_function" "$2" "$3"
      ;;
    hook)
      # shellcheck disable=SC2016
      "${hook_shell[@]}" -c '
        . "$1"
        sourceRoot=$(basename "$2")
        cd "$(dirname "$2")"
        for hook in "${postUnpackHooks[@]}"; do "$hook"; done
        prefix=$3 name=pkg-1.0
        for hook in "${fixupOutputHooks[@]}"; do "$hook"; done
      ' bash "$hook" "$2" "$3"
      ;;
    hook-after-leaving)
      # shellcheck disable=SC2016
      "${hook_shell[@]}" -c '
        . "$1"
        sourceRoot=$(basename "$2")
        cd "$(dirname "$2")"
        for hook in "${postUnpackHooks[@]}"; do "$hook"; done
        cd "$3"
        prefix=$3 name=pkg-1.0
        for hook in "${fixupOutputHooks[@]}"; do "$hook"; done
      ' bash "$hook" "$2" "$3"
      ;;
    hook-unpack-without-source-root)
      # shellcheck disable=SC2016
      "${hook_shell[@]}" -c '
        . "$1"
        cd "$2"
        for hook in "${postUnpackHooks[@]}"; do "$hook"; done
        prefix=$3 name=pkg-1.0
        for hook in "${fixupOutputHooks[@]}"; do "$hook"; done
      ' bash "$hook" "$2" "$3"
      ;;
    hook-without-unpack)
      # shellcheck disable=SC2016
      "${hook_shell[@]}" -c '
        . "$1"
        cd "$2"
        prefix=$3 name=pkg-1.0
        for hook in "${fixupOutputHooks[@]}"; do "$hook"; done
      ' bash "$hook" "$2" "$3"
      ;;
  esac
}

# installed STDENV SOURCE: the files and the empty directories install puts
# into a fresh output directory, as paths below it in byte order, one to a
# line.
installed() {
  local output=$work/output
  rm -rf "$output"
  mkdir -p "$output"
  install "$1" "$2" "$output" || return
  (cd "$output" && find . -mindepth 1 \( -type f -o -type d -empty \) | LC_ALL=C sort | sed 's|^\./||')
}

# check LABEL STDENV WANT SOURCE: whether STDENV exits successfully having
# installed the files WANT, as the lines of a list, and what it did if not.
check() {
  local label=$1 stdenv=$2 want=$3 source=$4 got status=0
  got=$(installed "$stdenv" "$source" 2>&1) || status=$?
  if [ "$status" = 0 ] && [ "$got" = "$want" ]; then
    return 0
  fi
  printf 'FAIL  %s, in the %s, which exited %s: wanted\n' "$label" "$stdenv" "$status"
  printf '%s\n' "$want" | sed 's/^/      /'
  printf '      and installed\n'
  printf '%s\n' "$got" | sed 's/^/      /'
  return 1
}

# expect LABEL WANT SOURCE: both stdenvs install the files WANT.
expect() {
  local label=$1 want=$2 source=$3 stdenv
  checked=$((checked + 1))
  for stdenv in seed hook; do
    if ! check "$label" "$stdenv" "$want" "$source"; then
      failures=$((failures + 1))
      return
    fi
  done
  printf 'ok    %s\n' "$label"
}

# with_directory DIRECTORY COMMAND...: COMMAND with licenseDirectory set, as
# a package sets it, to DIRECTORY.
with_directory() {
  local licenseDirectory=$1
  export licenseDirectory
  shift
  "$@"
}

# with_pname PNAME COMMAND...: COMMAND with pname set, as a package sets it,
# to PNAME.
with_pname() {
  local pname=$1
  export pname
  shift
  "$@"
}

lines() {
  printf '%s\n' "$@"
}

prefix=share/licenses/pkg-1.0

expect "the files GNU packages carry are installed" \
  "$(lines "$prefix/COPYING" "$prefix/COPYING.LIB" "$prefix/COPYING.RUNTIME" "$prefix/COPYING3" "$prefix/COPYING3.LIB")" \
  "$(tree COPYING COPYING.LIB COPYING3 COPYING3.LIB COPYING.RUNTIME configure Makefile.in)"

expect "LICENSE, LICENCE and UNLICENSE are installed with or without a suffix" \
  "$(lines "$prefix/LICENCE" "$prefix/LICENSE" "$prefix/LICENSE-MIT" "$prefix/LICENSE.txt" "$prefix/UNLICENSE")" \
  "$(tree LICENSE LICENSE.txt LICENSE-MIT LICENCE UNLICENSE README)"

expect "COPYRIGHT, NOTICE and DISCLAIMER are installed" \
  "$(lines "$prefix/COPYRIGHT" "$prefix/DISCLAIMER.PD" "$prefix/NOTICE" "$prefix/NOTICE.txt")" \
  "$(tree COPYRIGHT NOTICE NOTICE.txt DISCLAIMER.PD)"

expect "a name is read without regard to case" \
  "$(lines "$prefix/Copying" "$prefix/License.md" "$prefix/license" "$prefix/notice")" \
  "$(tree Copying License.md license notice)"

expect "a suffix may follow an underscore" \
  "$(lines "$prefix/COPYING_LIB" "$prefix/LICENSE_MIT" "$prefix/notice_third_party")" \
  "$(tree LICENSE_MIT COPYING_LIB notice_third_party README_LICENSE)"

expect "a directory is installed with what it holds" \
  "$(lines "$prefix/COPYING.MinGW-w64/inner.txt" "$prefix/LICENSES/inner.txt")" \
  "$(tree COPYING.MinGW-w64/ LICENSES/ include/)"

# A name linked to a file or a directory elsewhere in the source is installed
# as what it names: a link in the output would point into the build directory.
expect "a name that is a link to a file or a directory is installed as what it names" \
  "$(lines "$prefix/LICENSE" "$prefix/LICENSES/inner.txt")" \
  "$(tree 'LICENSE->docs/license-text.txt' 'LICENSES->docs/licenses' docs/license-text.txt docs/licenses/)"

# The same holds for a link inside a directory that is installed, which cp -H
# alone would copy as a link: the output holds no link that points back into
# the source.  The listing holds files and empty directories only, so a link
# left in the output is missing from it.
expect "a link inside an installed directory is installed as what it names" \
  "$(lines "$prefix/LICENSES/MIT.txt" "$prefix/LICENSES/alias.txt" "$prefix/LICENSES/texts/inner.txt")" \
  "$(tree LICENSES/MIT.txt 'LICENSES/alias.txt->../docs/MIT-text.txt' 'LICENSES/texts->../docs/texts' docs/MIT-text.txt docs/texts/)"

# A name linked to nothing has no text to install, and the files beside it
# are installed all the same.
expect "a name that is a link to nothing is skipped" \
  "$prefix/LICENSE" \
  "$(tree 'COPYING->missing.txt' LICENSE)"

expect "a file that only has a license's word in its name is not" \
  "" \
  "$(tree README-LICENSE licensing.c noticeboard.txt copyrighted.h)"

expect "a file below the top directory is not" \
  "" \
  "$(tree src/COPYING doc/LICENSE)"

expect "a source with no license file installs nothing, not even an empty directory" \
  "" \
  "$(tree README configure)"

# licenseDirectory names the directory the files are read from, below the
# top directory, as a package that builds in a subdirectory of its source
# sets it.
source=$(tree COPYING.MinGW-w64/ sub/COPYING sub/README sub/docs/LICENSE other/COPYING)
with_directory sub expect "licenseDirectory names the directory the license files are read from" \
  "$prefix/COPYING" \
  "$source"

with_directory sub/docs expect "licenseDirectory may name a directory more than one level down" \
  "$prefix/LICENSE" \
  "$source"

with_directory . expect "licenseDirectory may name the top directory" \
  "$prefix/COPYING.MinGW-w64/inner.txt" \
  "$source"

# expect_failure LABEL SOURCE MESSAGE: both stdenvs fail to install, and
# what they say matches the pattern MESSAGE.
expect_failure() {
  local label=$1 source=$2 pattern=$3 stdenv output=$work/output status message
  checked=$((checked + 1))
  for stdenv in seed hook; do
    rm -rf "$output"
    mkdir -p "$output"
    status=0
    message=$(install "$stdenv" "$source" "$output" 2>&1) || status=$?
    # The pattern is a glob, so it is not quoted.
    # shellcheck disable=SC2053
    if [ "$status" = 0 ] || [[ $message != $pattern ]]; then
      printf 'FAIL  %s, in the %s, which exited %s and said: %s\n' "$label" "$stdenv" "$status" "$message"
      failures=$((failures + 1))
      return
    fi
  done
  printf 'ok    %s\n' "$label"
}

# The name is what a package mistypes.
with_directory subb expect_failure "a licenseDirectory that is not a directory fails the build" "$source" \
  '*license files: */subb is not a directory*'

# A link inside an installed directory that names nothing would leave a link
# in the output that names nothing, so cp fails and the build with it.
expect_failure "a link to nothing inside an installed directory fails the build" \
  "$(tree LICENSES/MIT.txt 'LICENSES/gone.txt->../docs/gone.txt')" \
  '*'

# expect_hook STDENV LABEL WANT SOURCE: the hook, in the build STDENV names,
# installs the files WANT.  The seed's function has one build, whose unpack
# always records the source root.
expect_hook() {
  local stdenv=$1 label=$2 want=$3 source=$4
  checked=$((checked + 1))
  if check "$label" "$stdenv" "$want" "$source"; then
    printf 'ok    %s\n' "$label"
  else
    failures=$((failures + 1))
  fi
}

# A build phase may leave the source directory before the fixup, which runs
# wherever the last phase ended.
expect_hook hook-after-leaving "the source root is read when the unpack ends, not when the fixup runs" \
  "$prefix/COPYING" \
  "$(tree COPYING)"

# A package with its own unpack phase may run the unpack hooks without
# setting sourceRoot, as the phases after the unpack allow.
expect_hook hook-unpack-without-source-root "an unpack phase that sets no sourceRoot installs the license files of the directory it ran in" \
  "$prefix/COPYING" \
  "$(tree COPYING)"

# A build that ran no unpack hook has no source, and the directory it is in
# is not one to read: it holds a license file here, and nothing may be
# installed, nor may the hook fail.
expect_hook hook-without-unpack "a build that ran no unpack hook installs nothing and does not fail" \
  "" \
  "$(tree COPYING)"

# The directory is named for the package, without its version, when it sets
# a pname, and for its name when it sets none, which the cases above hold.
with_pname pkg expect "the directory is named for pname when a package sets one" \
  "share/licenses/pkg/COPYING" \
  "$(tree COPYING)"

# An output that is not a directory has nothing to install into, and a
# package that writes one still builds.
expect_file_output() {
  local stdenv=$1 source=$2 output=$work/file-output status=0
  checked=$((checked + 1))
  rm -rf "$output"
  echo built > "$output"
  install "$stdenv" "$source" "$output" || status=$?
  if [ "$status" = 0 ] && [ "$(cat "$output")" = built ]; then
    printf 'ok    an output that is a file is left as it is, in the %s\n' "$stdenv"
  else
    printf 'FAIL  an output that is a file, in the %s: exited %s\n' "$stdenv" "$status"
    failures=$((failures + 1))
  fi
}

source=$(tree COPYING)
expect_file_output seed "$source"
expect_file_output hook "$source"

if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
