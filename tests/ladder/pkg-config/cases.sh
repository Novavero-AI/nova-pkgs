# shellcheck shell=bash
# The cases of pkg-config over .pc files made for them (pc), which install
# nothing: what is asked of them, with what it prints and how it exits, and
# how the environment says where they are.  tests/ladder/pkg-config.nix's
# cases runs this in a build, with pkg-config on PATH.
#
# Usage: cases.sh PC_DIRECTORY
#
# The flags are in the order pkgconf gives them, which is not the only order
# that links.
#
# No set -e: a case that fails is the output, not a reason to stop before the
# rest have run.
pc=${1:?the directory of the .pc files}
pc=${pc//\\//}
status=0
count=0

# check LABEL WANT GOT
check() {
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then
    echo "ok    $1"
  else
    printf 'FAIL  %s\n  wanted %s\n  got    %s\n' "$1" "$2" "$3"
    status=1
  fi
}

# ask ARGUMENT...: what pkg-config prints, less the space it ends a line of
# flags with, and its exit status where it fails.  An error is left out, but
# for the case that reads it.
ask() {
  local out code
  out=$(pkg-config "$@" 2> /dev/null)
  code=$?
  while [[ $out == *' ' ]]; do out=${out% }; done
  if ((code != 0)); then out+="${out:+ }exit $code"; fi
  printf '%s' "$out"
}

export PKG_CONFIG_PATH=$pc

check "a version" 1.2.0 "$(ask --modversion base)"
check "a variable" C:/base "$(ask --variable=prefix base)"
check "a variable made of another" C:/base/lib "$(ask --variable=libdir base)"
check "a variable given another value" D:/x/lib "$(ask --define-variable=prefix=D:/x --variable=libdir base)"

check "a package that is there exists" "" "$(ask --exists base)"
check "one that is not does not" "exit 1" "$(ask --exists nothing)"
check "a version that is new enough" "" "$(ask --atleast-version=1.2 base)"
check "and one that is not" "exit 1" "$(ask --atleast-version=1.3 base)"
check "a version in a module's name" "" "$(ask --exists 'base >= 1.2 base < 2')"
check "one that does not hold" "exit 1" "$(ask --exists 'base < 1.2')"
check "a requirement no package meets" "exit 1" "$(ask --exists too-new)"

check "the flags of one package" "-IC:/base/include -LC:/base/lib -lbase" "$(ask --cflags --libs base)"
check "Requires" "base >= 1.0" "$(ask --print-requires middle)"
check "brings the other package's flags" \
  "-IC:/middle/include -IC:/base/include -LC:/middle/lib -lmiddle -LC:/base/lib -lbase" \
  "$(ask --cflags --libs middle)"
check "Requires.private is no Requires" "" "$(ask --print-requires hidden)"
check "Requires.private" "base >= 1.0" "$(ask --print-requires-private hidden)"
check "brings its include directory" "-IC:/hidden/include -IC:/base/include" "$(ask --cflags hidden)"
check "and not its library" "-LC:/hidden/lib -lhidden" "$(ask --libs hidden)"
check "but with --static, and the private libraries of both" \
  "-LC:/hidden/lib -lhidden -lcrypt32 -LC:/base/lib -lbase -lws2_32" "$(ask --static --libs hidden)"
check "and the private definitions" "-IC:/hidden/include -IC:/base/include -DHIDDEN_STATIC" \
  "$(ask --static --cflags hidden)"

check "every kind of compiler flag" \
  '-I/opt/flags/include/flags-3.0 -I/opt/flags/include/pango-1.0 -I/opt/flags/lib/flags/include -DFLAGS_WIN32 -DFLAGS_VERSION=3 -DFLAGS_NAME=\"flags\" -mms-bitfields -pthread' \
  "$(ask --cflags flags)"
check "the include directories alone" \
  "-I/opt/flags/include/flags-3.0 -I/opt/flags/include/pango-1.0 -I/opt/flags/lib/flags/include" \
  "$(ask --cflags-only-I flags)"
check "and the others alone" \
  '-DFLAGS_WIN32 -DFLAGS_VERSION=3 -DFLAGS_NAME=\"flags\" -mms-bitfields -pthread' \
  "$(ask --cflags-only-other flags)"
check "every kind of linker flag" \
  "-L/opt/flags/lib -lflags-3 -lgdk-3 -lz -Wl,-luuid -mwindows" "$(ask --libs flags)"

# As a makefile's recipe or a configure script reads them, which is what the
# backslash is there for.
eval "words=($(pkg-config --cflags spaces))"
# shellcheck disable=SC2154
check "a path with a space is one word to a shell" \
  "1 -IC:/Program Files/spaces/include" "${#words[@]} ${words[*]}"

mkdir -p other "with space"
sed 's/^Version:.*/Version: 7/' "$pc/base.pc" > other/base.pc
cp other/base.pc "with space/base.pc"
check "PKG_CONFIG_PATH is a list, separated by ;, whose first wins" 7 \
  "$(PKG_CONFIG_PATH="$PWD/other;$pc" ask --modversion base)"
check "and whose later ones are read" 2.0 "$(PKG_CONFIG_PATH="$PWD/other;$pc" ask --modversion middle)"
check "a directory with a space" 7 "$(PKG_CONFIG_PATH="$PWD/with space" ask --modversion base)"
check "a directory spelled with backslashes" 7 \
  "$(PKG_CONFIG_PATH="${PWD//\//\\}\\other" ask --modversion base)"
check "PKG_CONFIG_LIBDIR is searched after PKG_CONFIG_PATH" 1.2.0 \
  "$(PKG_CONFIG_LIBDIR="$PWD/other" ask --modversion base)"
check "and without it" 7 "$(PKG_CONFIG_PATH='' PKG_CONFIG_LIBDIR="$PWD/other" ask --modversion base)"
check "in place of pkg-config's own directories" "exit 1" \
  "$(PKG_CONFIG_PATH='' PKG_CONFIG_LIBDIR="$PWD/other" ask --exists libpkgconf)"

check "PKG_CONFIG_SYSROOT_DIR goes before a path from the root" \
  "-LC:/sysroot/opt/flags/lib -lflags-3 -lgdk-3 -lz -Wl,-luuid -mwindows" \
  "$(PKG_CONFIG_SYSROOT_DIR=C:/sysroot ask --libs flags)"
check "and not before one that is under it already" "-IC:/base/include" \
  "$(PKG_CONFIG_SYSROOT_DIR=C:/base ask --cflags base)"

check "the prefix is the file's own, wherever the file is" C:/base "$(ask --variable=prefix base)"
mkdir -p moved/lib/pkgconfig
cp "$pc/base.pc" moved/lib/pkgconfig
check "in lib/pkgconfig too, where the hook's PKG_CONFIG_DONT_DEFINE_PREFIX has it kept" C:/base \
  "$(PKG_CONFIG_PATH="$PWD/moved/lib/pkgconfig" ask --variable=prefix base)"

message=$(pkg-config --print-errors --exists nothing 2>&1)
check "the error names the package" yes "$([[ $message == *nothing* ]] && echo yes)"

echo "$count cases, exit $status"
exit "$status"
