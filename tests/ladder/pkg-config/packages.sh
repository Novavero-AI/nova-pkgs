# shellcheck shell=bash
# shellcheck disable=SC2154,SC2046
# What pkg-config says of the packages of the set that install a .pc file,
# found by the search path pkgconf's setup hook makes of a build's inputs.
# tests/ladder/pkg-config.nix's packages runs this in a build.
#
# $expected has a line for each module: its name, its version and the store
# path of its package.
status=0

fail() {
  echo "FAIL  $*"
  status=1
}

mapfile -t lines <<< "$expected"
for line in "${lines[@]}"; do
  read -r module version package <<< "$line"
  [[ -n $module ]] || continue
  package=${package//\\//}

  pkg-config --print-errors --exists "$module" || fail "$module is not found"
  got=$(pkg-config --modversion "$module")
  [[ $got == "$version" ]] || fail "$module: version $got, not $version"

  # The files of cJSON and SPIRV-Headers have no prefix, which pkg-config prints
  # nothing for.
  prefix=$(pkg-config --variable=prefix "$module")
  [[ $prefix == "$package" || ($module == @(libcjson|SPIRV-Headers) && -z $prefix) ]] ||
    fail "$module: prefix $prefix, not $package"

  # Each directory it names is there, and one is the package's own.
  own=
  for flag in $(pkg-config --cflags-only-I --libs-only-L "$module"); do
    [[ -d ${flag:2} ]] || fail "$module: ${flag:2} is no directory"
    [[ $flag == "-I$package/include"* ]] && own=yes
  done
  [[ -n $own ]] || fail "$module: no include directory in $package"

  # Its libraries link.
  echo 'int main (void) { return 0; }' > link.c
  gcc -o link.exe link.c $(pkg-config --cflags --libs "$module") || fail "$module does not link"
  gcc -o link.exe link.c $(pkg-config --static --cflags --libs "$module") || fail "$module does not link with --static"
  echo "$module $got: $(pkg-config --libs-only-l "$module")"
done
exit "$status"
