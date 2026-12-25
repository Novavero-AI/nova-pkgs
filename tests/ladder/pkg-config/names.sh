# shellcheck shell=bash
# shellcheck disable=SC2154
# Prints pkgs/library-names.json: the name of each .pc file, library, program and
# CMake package file that the packages install, with the package.  A package file
# is one in the prefix, in its cmake directory, or under lib or share in a
# library's own directory or that one's cmake directory.
# tests/ladder/pkg-config.nix's names runs this in a build, where setup.sh has
# a pattern that matches nothing be no word.
#
# $installed has a line for each package, its attribute and its store path, and
# $modules the names in pkgs/find-module-names.nix, for each of which CMake is
# to have a module, that of a component being the name before its ::.
found=
while read -r package path; do
  path=${path//\\//}
  if [[ $package == cmake ]]; then
    for name in $modules; do
      module=("$path"/share/cmake-*/Modules/Find"${name%%::*}".cmake)
      ((${#module[@]})) || { echo "pkgs/find-module-names.nix: CMake has no Find${name%%::*}.cmake" >&2; exit 1; }
    done
  fi
  for file in "$path"/bin/*.exe "$path"/{lib,share}/pkgconfig/*.pc "$path"/lib/lib*.a "$path"/{,cmake/,{lib,share}/{,cmake/}*/,{lib,share}/*/cmake/}*{C,-c}onfig.cmake; do
    name=${file##*/}
    case $name in
      *.exe) name="program ${name%.exe}" ;;
      *.pc) name="pkg-config ${name%.pc}" ;;
      *.dll.a) name=${name%.dll.a} name="link ${name#lib}" ;;
      *.a) name=${name%.a} name="link ${name#lib}" ;;
      *-config.cmake) name="cmake ${name%-config.cmake}" ;;
      *) name="cmake ${name%Config.cmake}" ;;
    esac
    found+="$name $package"$'\n'
  done
done <<< "$installed"

last=
while read -r kind name package; do
  if [[ $kind == "$last" ]]; then
    echo ,
  else
    [[ -z $last ]] && echo "{" || printf '\n  },\n'
    printf '  "%s": {\n' "$kind"
    last=$kind
  fi
  printf '    "%s": "%s"' "$name" "$package"
done < <(printf %s "$found" | LC_ALL=C sort -u)
printf '\n  }\n}\n'
