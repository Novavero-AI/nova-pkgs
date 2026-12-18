# shellcheck shell=bash
# shellcheck disable=SC2154
# A setup hook: the fixup of each output copies what states the source's
# license to $prefix/share/licenses/$pname, or to $name for a package that
# sets no pname, so that what a binary cache serves carries the license text
# of the program it holds.  That is the files and directories of the source's
# top directory named COPYING, LICENSE, LICENCE, LICENSES, UNLICENSE,
# COPYRIGHT, NOTICE or DISCLAIMER, in any case and with or without a suffix
# after a '-', '.', '_' or a digit (COPYING.LIB, COPYING3, LICENSE-MIT,
# COPYING.MinGW-w64).  A package whose build moves into a subdirectory of the
# source, so that the license of the program it builds is not in the top
# directory, names that subdirectory in $licenseDirectory.  A directory with
# none installs nothing, and so does an output that is not a directory; a
# $licenseDirectory that is not a directory fails the build, so that a
# misspelling does not lose the license.  A link, at the top or inside a
# directory, is copied as the file or directory it names, since the file may
# be elsewhere in the source and a link in the output would dangle; a link at
# the top that names nothing is skipped, and one inside a directory that names
# nothing fails the build.  The seed stdenv's setup.sh does the same at the
# end of its install phase, and tests/license-files-cases.sh holds the two to
# the same names.

# The source's top directory as an absolute path, taken when the unpack phase
# has chosen it: sourceRoot names it relative to where the sources were
# unpacked, and a later phase may leave it.  A package whose own unpack phase
# sets no sourceRoot has its source in the directory the unpack ran in, which
# is where the phases after it start.  A package that unpacks nothing has no
# source, and no license files are installed.
recordLicenseSourceRoot() {
  licenseSourceRoot=$(cd -- "${sourceRoot:-.}" && pwd)
}

# setup.sh sets nullglob, so a directory with no entries expands to nothing
# and the loop does not run; a link that names nothing is not -e, and is
# skipped.
installLicenseFiles() {
  [[ -n "${licenseSourceRoot:-}" && -d "$prefix" ]] || return 0

  local directory="$licenseSourceRoot/${licenseDirectory:-.}"
  local destination="$prefix/share/licenses/${pname:-$name}" file base
  if [[ ! -d "$directory" ]]; then
    echo "license files: $directory is not a directory" >&2
    return 1
  fi
  for file in "$directory"/*; do
    [[ -e "$file" ]] || continue
    base="${file##*/}"
    base="${base,,}"
    case "${base%%[-._0-9]*}" in
      licen[cs]e | licen[cs]es | unlicen[cs]e | copying | copyright | notice | disclaimer)
        mkdir -p "$destination"
        cp -RL "$file" "$destination/"
        ;;
    esac
  done
}

postUnpackHooks+=(recordLicenseSourceRoot)
fixupOutputHooks+=(installLicenseFiles)
