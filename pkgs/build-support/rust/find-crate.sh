# nova-nix: prints the directory of a crate in the tree of a git repository,
# relative to the tree.
#
# A Cargo.lock names the repository and not the directory, so cargo reads the
# Cargo.toml of every directory, a directory before those inside it and these in
# the order of their names, and takes the first that is the crate's.  A
# repository can hold a second crate of the same name and version, such as one
# its tests use, so this looks in the same order, and passes over a directory
# whose name starts with a dot, as cargo does.
#
# cargo also reads the crates another one names by path straight after that
# one, and passes over a target directory beside a Cargo.toml, a submodule and a
# Cargo.toml it cannot load.  This does not, which matters only where a
# repository has one crate twice under one version.
#
# A crate can take its version from its workspace, the nearest one above it.
# Where that states another version, or none, the crate is taken if no other is
# the one looked for, since a crate can be of a workspace farther away.
#
# Usage: sh find-crate.sh TREE NAME VERSION
set -eu

tree=${1:?the tree}
name=${2:?the name of the crate}
version=${3:?the version of the crate}

cd "$tree"

# The byte 1 stands for a slash while the directories are sorted.  It comes
# before every character of a name, so what is inside a directory follows it.
find . -name '.?*' -prune -o -type f -name Cargo.toml -print |
  sed 's|/Cargo\.toml$||' | tr / '\001' | LC_ALL=C sort | tr '\001' / |
  awk -v name="$name" -v version="$version" '
    # The string a line gives its key, or workspace where the workspace does.
    function value(line) {
      if (line ~ /^[^=]*workspace/ || line ~ /=[ \t]*\{[ \t]*workspace/) return "workspace"
      sub(/^[^=]*=[ \t]*/, "", line)
      quote = substr(line, 1, 1)
      line = substr(line, 2)
      return substr(line, 1, index(line, quote) - 1)
    }
    # The version of the nearest workspace at a directory or above it, whose
    # Cargo.toml has been read by now.
    function workspace_version(directory) {
      while (!(directory in shared) && sub(/\/[^\/]*$/, "", directory)) {}
      return shared[directory]
    }
    {
      manifest = $0 "/Cargo.toml"
      table = its_name = its_version = ""
      while ((getline line < manifest) > 0) {
        if (line ~ /^[ \t]*\[/) {
          table = line
          gsub(/[ \t]|\].*/, "", table)
          if (table ~ /^\[workspace(\.|$)/ && !($0 in shared)) shared[$0] = ""
        }
        else if (table == "[package" && its_name == "" && line ~ /^[ \t]*name[ \t]*=/) its_name = value(line)
        else if (table == "[package" && its_version == "" && line ~ /^[ \t]*version[ \t.]*(workspace[ \t]*)?=/) its_version = value(line)
        else if (table == "[workspace.package" && line ~ /^[ \t]*version[ \t]*=/) shared[$0] = value(line)
      }
      close(manifest)
      if (its_name != name) next
      # cargo gives a crate that states no version this one.
      if (its_version == "") its_version = "0.0.0"
      if (its_version == "workspace") {
        its_version = workspace_version($0)
        if (inherits == "") inherits = $0
      }
      if (its_version == version) { found = $0; exit }
    }
    END {
      if (found == "") found = inherits
      if (found == "") exit 1
      print found
    }
  ' || {
  echo "$tree has no crate $name $version" >&2
  exit 1
}
