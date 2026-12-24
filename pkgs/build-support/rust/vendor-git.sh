# nova-nix: lays out the crates of a Cargo.lock that names git repositories, in
# $out: what ./vendor.sh lays out for the crates of crates.io, and
#   git-<n>/<name>-<version>/  each crate of the <n>th repository
# with a source replacement for each repository in .cargo/config.toml.
#
# A repository has a directory source of its own, since two of them, or one and
# crates.io, can each have a crate of the same name and version.
#
# Run by busybox-w32's sh as the builder of import-cargo-lock.nix's
# derivation, which passes, with what vendor.sh takes:
#   $vendor          vendor.sh
#   $findCrate       find-crate.sh
#   $gitSourcesPath  a file with a line for each repository: its URL, then
#                    branch, tag or rev and its value where Cargo.toml has one
#   $gitCratesPath   a file with a line for each crate: the number of its
#                    repository, the repository's tree, its name and its
#                    version
set -e

. "$vendor"

# What a percent-encoded value stands for, as it is written in a TOML string: of
# the characters a git ref may have, a quote alone has to be escaped there.
decoded() {
  printf '%s\n' "$1" | LC_ALL=C awk '
    function digit(character) { return index("0123456789ABCDEF", character) - 1 }
    {
      while (match($0, /%[0-9A-F][0-9A-F]/)) {
        byte = sprintf("%c", 16 * digit(substr($0, RSTART + 1, 1)) + digit(substr($0, RSTART + 2, 1)))
        if (byte == "\"") byte = "\\\""
        printf "%s%s", substr($0, 1, RSTART - 1), byte
        $0 = substr($0, RSTART + 3)
      }
      print
    }
  '
}

number=0
while read -r url kind value; do
  number=$((number + 1))
  value=$(decoded "$value")
  {
    printf '\n[source.git-%s]\ngit = "%s"\n' "$number" "$url"
    if [ -n "$kind" ]; then printf '%s = "%s"\n' "$kind" "$value"; fi
    printf 'replace-with = "vendored-git-%s"\n' "$number"
    printf "\n[source.vendored-git-%s]\ndirectory = '%s'\n" "$number" "$out/git-$number"
  } >> "$out/.cargo/config.toml"
done < "$gitSourcesPath"

isWorkspace() {
  grep -q '^[[:space:]]*\[[[:space:]]*workspace[].[:space:]]' "$1/Cargo.toml" 2> /dev/null
}

# The [package] table's own workspace key, which names the directory of the
# workspace, relative to the crate's.
statedWorkspace() {
  awk -F "[\"']" '
    /^[ \t]*\[/ { inside = /^[ \t]*\[[ \t]*package[ \t]*\]/ }
    inside && /^[ \t]*workspace[ \t]*=/ { print $2; exit }
  ' "$1/Cargo.toml"
}

# Copies the files of a crate, FROM to TO, with those a link leads to in place of
# the link: a crate's licence is often a link to its repository's, and its
# sources can be links too.
#
# A sandboxed build on Windows may not ask where a link leads, which cp does to
# copy what is there, so a link is opened like a file, and one that does not open
# as one is listed as a directory.
copyCrate() {
  mkdir -p "$2"
  (cd "$1" && find . -type f) > "$PWD/crate-files"
  tar -c -f "$PWD/crate.tar" -C "$1" -T "$PWD/crate-files"
  tar -x -f "$PWD/crate.tar" -C "$2"
  chmod -R u+w "$2"
  (cd "$1" && find . -type l) > "$PWD/crate-links"
  while read -r link; do
    mkdir -p "$2/${link%/*}"
    copyFile "$1/$link" "$2/$link" || copyLinkedDirectory "$1/$link" "$2/$link"
  done < "$PWD/crate-links"
}

# Fails, and leaves nothing at TO, where FROM is no file.
copyFile() {
  if ! cat "$1" > "$2" 2> /dev/null; then
    rm "$2"
    return 1
  fi
}

# Copies the files of the directory a link leads to.  A pattern lists it, since
# find passes over a link it is given.  Links to files in it are followed and
# links to directories are not, which could lead round in a circle.
copyLinkedDirectory() {
  for entry in "$1"/* "$1"/.[!.]*; do
    find "$entry" ! -type d 2> /dev/null || :
  done > "$PWD/linked-files"
  if [ ! -s "$PWD/linked-files" ]; then
    echo "$1 leads to nothing and is left out" >&2
  fi
  while read -r file; do
    copy=$2${file#"$1"}
    mkdir -p "${copy%/*}"
    copyFile "$file" "$copy" || echo "$file leads to no file and is left out" >&2
  done < "$PWD/linked-files"
}

# A crate can take its version, its dependencies and more from the workspace it
# is in, which cargo looks for in the directories above it.  A crate laid out
# alone has none there, so its [package] table names the one in the tree.
while read -r number tree name version; do
  directory=$tree/$(sh "$findCrate" "$tree" "$name" "$version")
  crate=$out/git-$number/$name-$version
  copyCrate "$directory" "$crate"
  # An empty list of file checksums, as in vendor.sh.  A lock has no checksum
  # for a crate from git.
  printf '{"files":{},"package":null}\n' > "$crate/.cargo-checksum.json"

  if isWorkspace "$directory"; then continue; fi
  workspace=$(statedWorkspace "$directory")
  if [ -n "$workspace" ]; then
    workspace=$directory/$workspace
  else
    workspace=$directory
    until isWorkspace "$workspace"; do
      if [ "$workspace" = "$tree/." ]; then continue 2; fi
      workspace=${workspace%/*}
    done
  fi
  # The path is passed in the environment, since awk reads a backslash in a -v
  # value as an escape.
  workspace=$workspace awk '
    /^[ \t]*\[/ { inside = 0 }
    inside && /^[ \t]*workspace[ \t]*=/ { next }
    { print }
    /^[ \t]*\[[ \t]*package[ \t]*\]/ {
      inside = 1
      print "workspace = \047" ENVIRON["workspace"] "\047"
    }
  ' "$directory/Cargo.toml" > "$crate/Cargo.toml"
done < "$gitCratesPath"
