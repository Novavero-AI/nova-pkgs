#!/usr/bin/env bash
# Run nova-nix init on each project in tests/ladder/init-cmake, on Windows, build
# the recipe that it writes and run the program from an empty directory with
# nothing but Windows' own directories on PATH.  init pins this checkout's
# commit, which it downloads from GitHub, so the commit has to be there, and a
# change to the package set that is not committed is not tested.
#
#   copied      has no install rule, asks for a CMake older than the set's one
#               takes, and brings a project along, whose DLL its program needs
#   installed   installs by a pattern its program and not the DLL that needs,
#               which links by name alone with a library of a package and one
#               of its own, and has an old program in its build folder
#   postbuild   installs a file that only its build makes, which stops the
#               rules where init tries them
#   downloaded  downloads a library by its git tag and one as an archive, has
#               a folder of its own for a third, downloads a file into that, and
#               has archives of one file, of a folder and a .DS_Store, and of a
#               folder and another file.  An old build, whose CMakeCache.txt is
#               gone, has another library for the third
#   shaders     finds glslc as a component of Vulkan and compiles shaders with it
#   refused     downloads a library that it patches and a file into that, takes
#               others from a junction, from behind it and from git's folder, and
#               needs one the set does not have, in a file whose name is not ASCII
#   unreachable downloads a library from a server that is not there
#
# Usage: init-cmake.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable
#
# No set -e: a check that fails is the output, not a reason to stop before
# the rest have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
root=$(cygpath -m "$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)")
rev=$(git -C "$root" rev-parse HEAD) || exit 1
work=$(cygpath -m "$(mktemp -d)")
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
cp -r "$root/tests/ladder/init-cmake/." "$work"
status=0

# fail MESSAGE [FILE]: the check fails with this message, and the end of the file.
fail() {
  echo "::error::$1"
  status=1
  [[ -z ${2-} ]] || tail -n 60 "$2"
}

mkdir "$work/installed/build"
echo old > "$work/installed/build/installed.exe"
(
  cd "$work/downloaded" && touch .DS_Store .other &&
    tar -cf file.tar -C words words.h &&
    tar -cf folder.tar .DS_Store words && tar -cf "it's both.tar" .other words &&
    mkdir words/.git && touch words/.git/config &&
    mkdir -p build/_deps/words-src && cd build/_deps/words-src &&
    echo '#define WORDS "old words"' > words.h &&
    echo 'FetchContent_Declare(old URL https://example.invalid/old.zip)
FetchContent_MakeAvailable(old)' > CMakeLists.txt
) || fail "the archives and the old build of downloaded could not be made"
needs=$'Gr\303\274\303\237e.cmake'
echo 'find_package(NovaAbsent REQUIRED)' > "$work/refused/$needs"
(
  cd "$work/refused" && mkdir -p .git words/.git &&
    touch .git/config words/.git/config words/words.h &&
    cmd //c 'mklink /J link words' && [[ -e link/words.h ]]
) || fail "the junction and git's folders of refused could not be made"

# init PROJECT: write the project's recipe.  What init says of a recipe is in
# $work/said, and why there is none in $work/log.
init() {
  "$nova_nix" init --nova-pkgs "$rev" "$work/$1" > "$work/said" 2> "$work/log"
}

# package PROJECT: the path of what the project's recipe builds.
package() {
  local out
  out=$("$nova_nix" build "$work/$1" --no-link 2> "$work/log" | tail -n 1) && cygpath -m "$out"
}

# same LABEL WANTED GOT
same() {
  if [[ $3 == "$2" ]]; then
    echo "ok    $1: $3"
  else
    fail "$1: wanted $2 and got $3"
  fi
}

# has LABEL FILE TEXT...: the file has each of these texts.
has() {
  local label=$1 file=$2 text
  shift 2
  for text; do
    if grep -qF -- "$text" "$file"; then
      echo "ok    $label: $text"
    else
      fail "$label: wanted $text in:" "$file"
    fi
  done
}

# builds PROJECT FILES PROGRAM OUTPUT [NAME...]: init writes a recipe, with notes
# that have these names, or none where no name is given, and the package has these
# files in bin, of which PROGRAM prints OUTPUT, less the carriage return the C
# library ends a line with.
builds() {
  local project=$1 files=$2 program=$3 output=$4 out edited got
  shift 4
  if ! init "$project"; then
    fail "init writes no recipe for $project:" "$work/log"
    return
  fi
  has "$project's pin" "$work/$project/default.nix" "$rev"
  grep '^note: ' "$work/said" > "$work/notes"
  if (($# == 0)); then
    [[ ! -s $work/notes ]] || fail "$project's recipe has notes:" "$work/notes"
  else
    has "$project's notes" "$work/notes" "$@"
  fi
  if ! out=$(package "$project"); then
    fail "$project does not build by the recipe that init writes:" "$work/log"
    cat "$work/$project/default.nix"
    return
  fi
  same "$project's files" "$files" "$(cd "$out/bin" && printf '%s, ' *)"
  got=$(cd "$work/empty" && PATH=$(cygpath -u "$SYSTEMROOT")/System32 "$out/bin/$program" 2>&1 || echo "exit $?")
  same "$project's program" "$output" "${got//$'\r'/}"
  echo '# Edited.' >> "$work/$project/default.nix"
  if edited=$(package "$project"); then
    same "$project's package after an edit of its recipe" "$out" "$edited"
  else
    fail "$project does not build after an edit of its recipe:" "$work/log"
  fi
}

# refuses PROJECT TEXT...: init writes no recipe, and says why with these texts.
refuses() {
  local project=$1
  shift
  init "$project"
  same "init's exit status for $project" 1 "$?"
  [[ ! -e $work/$project/default.nix ]] || fail "init refuses $project and writes a recipe:" "$work/$project/default.nix"
  has "init's refusal of $project" "$work/log" "$@"
}

builds copied "it's copied.exe, libvoice.dll, words.dll, " "it's copied.exe" "words and a voice, zlib 1.3.2" \
  Doxygen "sing.exe (brought)"
builds installed "installed.exe, libcore.dll, " installed.exe "lz4 1"
builds postbuild "levels.dat, postbuild.exe, " postbuild.exe "built" levels.dat
builds downloaded "downloaded.exe, libcjson.dll, libz.dll, " downloaded.exe "1.7.19 1.3.2 1.10.0 words" zlib
builds shaders "shaders.exe, " shaders.exe $'GLSL: SPIR-V 1.3, valid\nHLSL: SPIR-V 1.3, valid'
# A name is before the reason for it, or its place.
refuses refused "NovaAbsent ($needs:1)" "CMake Error at $needs:1 (find_package):" "link (" "linked (" "git (" "inner (" "words (" PATCH_COMMAND
refuses unreachable "unable to download 'https://example.invalid/words.zip'"

exit "$status"
