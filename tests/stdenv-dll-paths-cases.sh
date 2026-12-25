#!/usr/bin/env bash
# What the stdenv's fixup makes of the DLLs an output imports, one case per
# rule of setup-hooks/dll-paths.sh and setup-hooks/bundle-dlls.sh, so that a
# rule that stops holding fails here, with no Windows and no linker.  Each
# case builds an output and its inputs, runs the two hooks over them in the
# order the stdenv does, and compares what the output's files import after
# it, or how the build failed.
#
# The PE files are stand-ins: the MZ and PE signatures a hook looks for, then
# the lines dllpath --list prints of the file.  The dllpath is a stand-in as
# well, which prints and rewrites those lines, and refuses what dllpath does:
# two operations on one name, a name the file has no slot for, and a file it
# cannot read.  tests/ladder/import-paths runs the same hooks with the
# ladder's linker and dllpath.
#
# Usage: stdenv-dll-paths-cases.sh [HOOKS]
#   HOOKS  the directory of the hooks, the repository's unless given
#
# tests/ladder/import-paths.nix's cases runs this in a build, under the
# ladder's bash, whose read differs from others' (dll-paths.sh), with
# busybox's tools.
#
# Needs bash 4.4 or later, as the hooks do for ${var,,} and inherit_errexit,
# so not the bash 3.2 macOS ships.
#
# No set -e: a mismatch is the output, not a reason to stop before the rest
# of the cases have run.
set -uo pipefail

hooks=${1:-}
if [ -z "$hooks" ]; then
  hooks=$(cd "$(dirname "${BASH_SOURCE[0]}")/../pkgs/stdenv/windows/setup-hooks" && pwd)
fi
work=$(mktemp -d)
start=$PWD
# From outside it, since Windows removes no directory a process is in.
trap 'cd "$start" && rm -rf "$work"' EXIT

# The options the stdenv's bash runs a build under.
hook_shell=("$BASH" -eu -o pipefail -O nullglob -O inherit_errexit)
checked=0
failures=0

# Every path a hook reads or writes starts with a drive letter, as on Windows.
# Elsewhere X: is a link in the directory the cases run in, back to it.
if [[ $work == [A-Za-z]:* ]]; then
  base=${work//\\//}
elif command -v cygpath > /dev/null; then
  base=$(cygpath -m "$work")
else
  ln -s . "$work/X:"
  base=X:
fi
cd "$work" || exit 1

cat > "$work/dllpath" << 'STUB'
set -euo pipefail
body() { tail -c +69 "$1"; }
if [ "$1" = --list ]; then
  echo "$2" >> "$STUB_LOG"
  if [ "$(body "$2")" = unreadable ]; then
    echo "dllpath: ${2##*/}: the import table has no end" >&2
    exit 1
  fi
  body "$2"
  exit 0
fi
declare -A paths=()
while [ "$1" = --replace ]; do
  if [ -n "${paths["${2,,}"]-}" ]; then
    echo "dllpath: $2 is named by two operations" >&2
    exit 2
  fi
  paths["${2,,}"]=$3
  shift 3
done
text=$(body "$1")
head -c 68 "$1" > "$1.new"
while IFS=$'\t' read -r kind slot linked current; do
  if [ "$slot" = slot ] && [ -n "${paths["${linked,,}"]-}" ]; then
    current=${paths["${linked,,}"]//\//\\}
  fi
  printf '%s\t%s\t%s\t%s\n' "$kind" "$slot" "$linked" "$current"
done <<< "$text" | sed 's/\t*$//' >> "$1.new"
mv "$1.new" "$1"
STUB

# pe FILE LINE...: a PE file whose listing is the lines, which are KIND SLOT
# NAME [CURRENT] with a space between, or whose body is the one word given.
pe() {
  local file=$1 line kind slot linked current
  shift
  mkdir -p "${file%/*}"
  {
    printf 'MZ'
    head -c 58 /dev/zero
    printf '\100\0\0\0PE\0\0'
    if [ "${1-}" = unreadable ]; then
      echo unreadable
      shift
    fi
    for line in "$@"; do
      read -r kind slot linked current <<< "$line"
      if [ "$kind" = section ]; then
        printf '%s\n' "${line// /$'\t'}"
        continue
      fi
      printf '%s\t%s\t%s\t%s\n' "$kind" "$slot" "$linked" "${current:-$linked}"
    done
  } > "$file"
}

# new_case: an empty output, toolchain and set of inputs.
new_case() {
  case_dir=$base/case
  rm -rf "$case_dir"
  mkdir -p "$case_dir/out" "$case_dir/toolchain"
  out=$case_dir/out
  inputs=()
  runtime=
  : > "$work/log"
}

# fixup OUTPUT: both hooks, over OUTPUT.
fixup() {
  # The script is the child shell's.
  # shellcheck disable=SC2016
  STUB_LOG="$base/log" STUB="$base/dllpath" DLLPATH=stub dllSearchPath="$case_dir/toolchain" \
    prefix=$1 runtimeDlls=$runtime "${hook_shell[@]}" -c '
      hooks=$1
      # A find that can start no program, as busybox started by a link is in
      # the Windows sandbox of nova-nix.
      find() {
        case " $* " in
          *" -exec "*) echo "find: cannot start a program" >&2; return 1 ;;
        esac
        command find "$@"
      }
      shift
      pkgsHostHost=() pkgsHostTarget=("$@") fixupOutputHooks=()
      stub() { "$BASH" "$STUB" "$@"; }
      . "$hooks/dll-paths.sh"
      . "$hooks/bundle-dlls.sh"
      for hook in "${fixupOutputHooks[@]}"; do "$hook"; done
    ' bash "$hooks" ${inputs[@]+"${inputs[@]}"}
}

# report LABEL WANT GOT
report() {
  checked=$((checked + 1))
  if [ "$2" = "$3" ]; then
    printf 'ok    %s\n' "$1"
  else
    printf 'FAIL  %s: wanted\n' "$1"
    printf '%s\n' "$2" | sed 's/^/      /'
    printf '      and found\n'
    printf '%s\n' "$3" | sed 's/^/      /'
    failures=$((failures + 1))
  fi
}

# listing FILE: what FILE imports now, with the case's directory left out and
# forward slashes.
listing() {
  tail -c +69 "$1" | tr "\\\\" / | sed "s|$case_dir/||g" | tr '\t' ' '
}

# passes LABEL FILE LINE...: the fixup passes, and FILE's listing is the
# lines.
passes() {
  local label=$1 file=$2 got
  shift 2
  if got=$(fixup "$out" 2>&1); then
    got=$(listing "$out/$file")
  else
    got="the fixup failed: $got"
  fi
  report "$label" "$(printf '%s\n' "$@")" "$got"
}

# fails LABEL MESSAGE: the fixup fails, and prints MESSAGE.
fails() {
  local label=$1 want=$2 got
  if got=$(fixup "$out" 2>&1); then
    got="the fixup passed: $got"
  elif got=${got//"$case_dir/"/} && [[ $got == *"$want"* ]]; then
    got=$want
  fi
  report "$label" "$want" "$got"
}

section="section 3 301"

new_case
pe "$out/bin/a.exe" "$section" "static slot Foo.dll" "static slot KERNEL32.dll"
pe "$case_dir/foo/bin/foo.dll" "$section" "static slot api-ms-win-crt-stdio-l1-1-0.dll"
inputs=("$case_dir/foo")
passes "an import is written with its path, found without regard to case, and Windows' own is not" bin/a.exe \
  "section 3 301" "static slot Foo.dll foo/bin/foo.dll" "static slot KERNEL32.dll KERNEL32.dll"

new_case
pe "$out/bin/a.exe" "$section" "static slot KERNEL32.dll" "static slot MSVCRT.dll"
fails "a second C library fails" \
  "bin/a.exe imports msvcrt.dll, a C library beside the stdenv's, which is the UCRT"

new_case
pe "$out/bin/a.exe" "section none" "static none msvcrt.dll"
passes "but not in a file linked without the section, such as a prebuilt program" bin/a.exe \
  "section none" "static none msvcrt.dll msvcrt.dll"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll" "static slot bar.dll"
pe "$out/lib/bar.dll" "$section"
pe "$case_dir/bar/bin/bar.dll" "$section"
pe "$case_dir/foo/lib/foo.dll" "$section"
inputs=("$case_dir/foo" "$case_dir/bar")
passes "a DLL is looked for in the output before the inputs, and under lib" bin/a.exe \
  "section 3 301" "static slot foo.dll foo/lib/foo.dll" "static slot bar.dll out/lib/bar.dll"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll"
pe "$case_dir/toolchain/foo.dll" "$section"
fails "a DLL found nowhere fails, though the toolchain is not an input" \
  "bin/a.exe imports foo.dll, which is not a system DLL and is in neither the output nor a declared input"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll"
pe "$case_dir/one/bin/foo.dll" "$section"
pe "$case_dir/two/bin/foo.dll" "$section"
inputs=("$case_dir/one" "$case_dir/two" "$case_dir/one")
fails "a DLL in two inputs fails, naming each once" \
  $'bin/a.exe imports foo.dll, which is in more than one place:\nfixup:   one/bin/foo.dll\nfixup:   two/bin/foo.dll'

# P copies foo.dll beside its program, for LoadLibrary or for a prebuilt
# file, and Q depends on P and on foo.dll's package.
new_case
pe "$case_dir/foo/bin/foo.dll" "$section"
pe "$out/bin/p.exe" "$section"
inputs=("$case_dir/foo")
runtime=foo.dll
first=$(fixup "$out" 2>&1) || printf '%s\n' "$first"
mv "$out" "$case_dir/p"
mkdir "$out"
pe "$out/bin/q.exe" "$section" "static slot foo.dll"
inputs=("$case_dir/p" "$case_dir/foo")
runtime=
passes "a DLL an input copied for LoadLibrary is found in its own package" bin/q.exe \
  "section 3 301" "static slot foo.dll foo/bin/foo.dll"

new_case
pe "$case_dir/foo/bin/foo.dll" "$section"
pe "$out/bin/p.exe" "section none" "static none foo.dll"
inputs=("$case_dir/foo")
first=$(fixup "$out" 2>&1) || printf '%s\n' "$first"
report "a file without the section has its DLL copied beside it" "bin/foo.dll" \
  "$(cat "$out/nix-support/copied-dlls" 2>&1)"
mv "$out" "$case_dir/p"
mkdir "$out"
pe "$out/bin/q.exe" "$section" "static slot foo.dll"
inputs=("$case_dir/p" "$case_dir/foo")
passes "a DLL an input bundled is found in its own package" bin/q.exe \
  "section 3 301" "static slot foo.dll foo/bin/foo.dll"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll" "delayed slot FOO.dll"
pe "$case_dir/foo/bin/foo.dll" "$section"
inputs=("$case_dir/foo")
passes "a DLL imported at load time and delay-loaded is written in both slots" bin/a.exe \
  "section 3 301" "static slot foo.dll foo/bin/foo.dll" "delayed slot FOO.dll foo/bin/foo.dll"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll $base/case/foo/bin/foo.dll"
pe "$case_dir/foo/bin/foo.dll" "$section"
passes "a slot that holds a path is left as it is" bin/a.exe \
  "section 3 301" "static slot foo.dll foo/bin/foo.dll"

new_case
pe "$out/share/a.bin" unreadable
fails "a PE file dllpath refuses fails, with dllpath's message" \
  $'dllpath: a.bin: the import table has no end\nfixup: dllpath cannot read share/a.bin'

new_case
mkdir -p "$out/share"
printf 'MZ is how this text starts, and it is longer than the header of a program is.\n' > "$out/share/text"
printf 'MZ' > "$out/share/short"
: > "$out/share/empty"
printf '\0MZ' > "$out/share/zero"
got=$(fixup "$out" 2>&1) || got="the fixup failed: $got"
report "a file that is not a PE file is not read" "" "$got$(cat "$work/log")"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll"
pe "$case_dir/foo/bin/foo.dll" "section none" "static none bar.dll"
inputs=("$case_dir/foo")
fails "an input's DLL linked without the section, which imports another by its name, fails" \
  "bin/a.exe imports foo/bin/foo.dll, which imports bar.dll by its bare name"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll"
pe "$out/lib/foo.dll" "section none" "static none bar.dll"
fails "so does the output's own, outside bin" \
  "bin/a.exe imports out/lib/foo.dll, which imports bar.dll by its bare name"

new_case
pe "$out/bin/a.exe" "$section" "static slot foo.dll"
pe "$out/bin/foo.dll" "section none" "static none bar.dll"
pe "$case_dir/bar/bin/bar.dll" "$section"
inputs=("$case_dir/bar")
passes "and in bin has its DLLs copied beside it" bin/a.exe \
  "section 3 301" "static slot foo.dll out/bin/foo.dll"
report "which are the copies listed" "bin/bar.dll" "$(cat "$out/nix-support/copied-dlls" 2>&1)"

new_case
pe "$out/bin/a.exe" "$section"
pe "$out/libexec/tool/b.exe" "$section"
pe "$out/lib/c.dll" "$section"
pe "$case_dir/foo/lib/foo.dll" "$section"
pe "$case_dir/bar/bin/bar.dll" "$section"
inputs=("$case_dir/foo" "$case_dir/bar")
runtime=$'foo.dll\n  bar.dll'
got=$(fixup "$out" 2>&1) || got="the fixup failed: $got"
got=$got$(cd "$out" && find . -type f | sort && sed "s|$case_dir/||" nix-support/runtime-dlls)
report "runtimeDlls are copied beside each program, and their paths recorded" \
  "$(printf '%s\n' ./bin/a.exe ./bin/bar.dll ./bin/foo.dll ./lib/c.dll ./libexec/tool/b.exe \
    ./libexec/tool/bar.dll ./libexec/tool/foo.dll ./nix-support/copied-dlls ./nix-support/runtime-dlls \
    foo/lib/foo.dll bar/bin/bar.dll)" "$got"

new_case
pe "$out/bin/a.exe" "$section"
touch "$work/foo.dll"
runtime='*.dll'
fails "a pattern in runtimeDlls is a name, and matches no file" \
  "runtimeDlls imports *.dll, which is not a system DLL"
rm "$work/foo.dll"

new_case
pe "$out/bin/a.exe" "$section"
runtime=Kernel32.dll
fails "a DLL of Windows in runtimeDlls fails, saying so" \
  "runtimeDlls names Kernel32.dll, a DLL of Windows"

new_case
pe "$out/bin/a.exe" "$section"
pe "$case_dir/foo/bin/foo.dll" "section none" "static none bar.dll"
inputs=("$case_dir/foo")
runtime=foo.dll
fails "a DLL in runtimeDlls that imports another by its name fails" \
  "runtimeDlls imports foo/bin/foo.dll, which imports bar.dll by its bare name"

new_case
pe "$out/lib/a.dll" "$section"
runtime=foo.dll
fails "runtimeDlls in an output with no program fails" "the output holds no program to copy a DLL beside"

if [ "$failures" -ne 0 ]; then
  printf '%s of %s cases failed\n' "$failures" "$checked"
  exit 1
fi
printf 'all %s cases passed\n' "$checked"
