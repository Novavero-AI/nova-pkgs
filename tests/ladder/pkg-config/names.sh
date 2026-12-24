# shellcheck shell=bash
# shellcheck disable=SC2154
# pkgs/library-names.json against what the packages install: each .pc file,
# library and CMake package file has its name there, with the package, and the
# package of each name installs it.  A cmake name that no package installs
# passes only where CMake has a module that finds it, Find<name>.cmake.  A
# package file is one in the prefix, in its cmake directory, or under lib or
# share in a library's own directory or that one's cmake directory.
# tests/ladder/pkg-config.nix's names runs this in a build, where setup.sh has
# a pattern that matches nothing be no word.
#
# $installed has a line for each package, its attribute and its store path, and
# $listed one for each name of the file, its kind, itself and its attribute.
status=0

fail() {
  echo "FAIL  pkgs/library-names.json: $*"
  status=1
}

found=
modules=()
while read -r package path; do
  path=${path//\\//}
  [[ $package != cmake ]] || modules=("$path"/share/cmake-*/Modules)
  for file in "$path"/{lib,share}/pkgconfig/*.pc "$path"/lib/lib*.a "$path"/{,cmake/,{lib,share}/{,cmake/}*/,{lib,share}/*/cmake/}*{C,-c}onfig.cmake; do
    name=${file##*/}
    case $name in
      *.pc) name="pkg-config ${name%.pc}" ;;
      *.dll.a) name=${name%.dll.a} name="link ${name#lib}" ;;
      *.a) name=${name%.a} name="link ${name#lib}" ;;
      *-config.cmake) name="cmake ${name%-config.cmake}" ;;
      *) name="cmake ${name%Config.cmake}" ;;
    esac
    found+="$name $package"$'\n'
  done
done <<< "$installed"

while read -r line; do
  grep -qxF -- "$line" <<< "$listed" || fail "$line is installed and not there"
done < <(printf %s "$found" | sort -u)
while read -r line; do
  grep -qxF -- "$line" <<< "$found" && continue
  name=${line#cmake }
  [[ $line == cmake\ * && -e ${modules[0]-}/Find${name%% *}.cmake ]] || fail "$line is there and not installed"
done <<< "$listed"
echo "$(wc -l <<< "$listed") library names, exit $status"
exit "$status"
