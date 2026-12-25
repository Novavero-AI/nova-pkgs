#!/usr/bin/env bash
# Ask init/cmake.nix for the recipe of each project in tests/ladder/init-cmake,
# as nova-nix init does, on Windows, build what it wrote in the project's folder
# and run the program from an empty directory with nothing but Windows' own
# directories on PATH.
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
work=$(cygpath -m "$(mktemp -d)")
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
cp -r "$root/tests/ladder/init-cmake/." "$work"
mkdir "$work/installed/build"
echo old > "$work/installed/build/installed.exe"
status=0
(
  cd "$work/downloaded" && touch .DS_Store .other &&
    tar -cf file.tar -C words words.h &&
    tar -cf folder.tar .DS_Store words && tar -cf "it's both.tar" .other words &&
    mkdir words/.git && touch words/.git/config &&
    mkdir -p build/_deps/words-src && cd build/_deps/words-src &&
    echo '#define WORDS "old words"' > words.h &&
    echo 'FetchContent_Declare(old URL https://example.invalid/old.zip)
FetchContent_MakeAvailable(old)' > CMakeLists.txt
) || status=1
needs=$'Gr\303\274\303\237e.cmake'
echo 'find_package(NovaAbsent REQUIRED)' > "$work/refused/$needs"
(
  cd "$work/refused" && mkdir -p .git words/.git &&
    touch .git/config words/.git/config words/words.h &&
    cmd //c 'mklink /J link words' > "$work/log" && [[ -e link/words.h ]]
) || status=1

# answer PROJECT EXPRESSION: the expression, in which answer is init/cmake.nix's
# to the project, as text.
answer() {
  if ! "$nova_nix" eval --read-write-mode --raw --expr "let
    answer = import (/. + \"$root/init/cmake.nix\") { project = \"$work/$1\"; name = \"$1\"; };
  in $2" 2> "$work/log"; then
    echo "::error::$1 has no answer:" >&2
    tail -n 60 "$work/log" >&2
    echo "no answer"
  fi
}

# same LABEL WANTED GOT
same() {
  if [[ $3 == "$2" ]]; then
    echo "ok    $1: $3"
  else
    echo "::error::$1: wanted $2 and got $3"
    status=1
  fi
}

# builds PROJECT NOTES HELD PROGRAM OUTPUT: the answer has these notes, and the
# package these files in bin, of which PROGRAM prints OUTPUT, less the carriage
# return the C library ends a line with.
builds() {
  local out got
  same "$1's notes" "$2" "$(answer "$1" 'builtins.concatStringsSep "\n" answer.notes')"
  printf 'let pkgs = import (/. + "%s") { }; in\n%s' "$root" "$(answer "$1" answer.expression)" > "$work/$1/default.nix"
  if ! out=$("$nova_nix" build "$work/$1" --no-link 2> "$work/log" | tail -n 1); then
    echo "::error::$1 did not build:" >&2
    tail -n 60 "$work/log" >&2
    status=1
    return
  fi
  out=$(cygpath -m "$out")
  same "$1's files" "$3" "$(cd "$out/bin" && printf '%s, ' *)"
  got=$(cd "$work/empty" && PATH=$(cygpath -u "$SYSTEMROOT")/System32 "$out/bin/$4" 2>&1 || echo "exit $?")
  same "$1's program" "$5" "${got//$'\r'/}"
  echo '# Edited.' >> "$work/$1/default.nix"
  same "$1's package after an edit of its recipe" "$out" \
    "$(cygpath -m "$("$nova_nix" build "$work/$1" --no-link 2> "$work/log" | tail -n 1)")"
}

builds copied "CMake does not find these, and configures the project without them: Doxygen
the project builds these for a project inside it, and they are not in the package: sing.exe (brought)
no install rule of the project's own puts a file in the package, so it holds the programs and DLLs alone, and no file that they read when they run" \
  "it's copied.exe, libvoice.dll, words.dll, " "it's copied.exe" "words and a voice, zlib 1.3.2"
builds installed "" "installed.exe, libcore.dll, " installed.exe "lz4 1"
builds postbuild "the project's install rules need more than init can try them with, so what they leave out is not known: file INSTALL cannot find \"build/levels.dat\"" \
  "levels.dat, postbuild.exe, " postbuild.exe "built"
builds downloaded "no install rule of the project's own puts a file in the package, so it holds the programs and DLLs alone, and no file that they read when they run
the project gives no hash of these downloads, and the recipe has them as they are today: zlib" \
  "downloaded.exe, libcjson.dll, libz.dll, " downloaded.exe "1.7.19 1.3.2 1.10.0 words"
builds shaders "" "shaders.exe, " shaders.exe $'GLSL: SPIR-V 1.3, valid\nHLSL: SPIR-V 1.3, valid'
unpinned="init pins what is at an http address, in git or as a file, or in the project"
same "refused" "nova-pkgs does not have what the project needs: NovaAbsent ($needs:1)
the project downloads these when it is configured or built, which nova-nix init does not pin: link ($unpinned), linked ($unpinned), git ($unpinned), inner ($unpinned), words (it uses PATCH_COMMAND)
the project does not build:

CMake Error at $needs:1 (find_package):" \
  "$(answer refused answer.refusal | head -n 5)"
answer unreachable answer.refusal > /dev/null 2>&1
same "unreachable" "while fetching words, which the project downloads" \
  "$(grep -o 'while fetching words.*' "$work/log")"

exit "$status"
