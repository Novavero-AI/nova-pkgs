#!/usr/bin/env bash
# Shows vendor-git.sh finding a crate in a repository's tree as cargo does,
# naming the workspace it takes settings from, and writing the source
# replacements, so that a script that cannot fail does not stand as one that
# passes.  Trees made here stand in for repositories.
#
# Portable to bash 3.2.
#
# Usage: vendor-git-cases.sh
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/vendor-git.XXXXXX")
trap 'chmod -R u+w "$root"; rm -rf "$root"' EXIT
failed=0

# manifest FILE LINE...: a Cargo.toml of the lines.
manifest() {
  local file=$1/Cargo.toml
  mkdir -p "$1"
  shift
  printf '%s\n' "$@" > "$file"
}

same() {
  if [ "$2" = "$3" ]; then
    echo "ok      $1"
  else
    printf 'not ok  %s\n  got:    %s\n  wanted: %s\n' "$1" "$2" "$3"
    failed=1
  fi
}

# finds NAME TREE CRATE VERSION DIRECTORY
finds() {
  same "$1" "$(sh "$here/find-crate.sh" "$root/$2" "$3" "$4" 2>&1)" "$5"
}

tree=$root/order
manifest "$tree" '[workspace]' 'members = ["crates/*"]' '[workspace.package]' 'version = "3.0.0"' \
  '[workspace.dependencies.x]' 'version = "9.0.0"'
manifest "$tree/.hidden" '[package]' 'name = "tool"' 'version = "1.0.0"'
manifest "$tree/crates/tool" '[package]' 'name = "tool"' 'version = "1.0.0"'
manifest "$tree/crates/tool/fixture" '[package]' 'name = "tool"' 'version = "1.0.0"'
manifest "$tree/crates/tool-next" '[package]' 'name = "tool"' 'version = "2.0.0"'
manifest "$tree/crates/tool/twice" '[package]' 'name = "twice"' 'version = "1.0.0"'
manifest "$tree/crates/tool-next/twice" '[package]' 'name = "twice"' 'version = "1.0.0"'
manifest "$tree/crates/inherits" '[package]' 'name = "shared"' 'version.workspace = true'
manifest "$tree/crates/inherits-inline" '[package]' 'name = "inline"' 'version = { workspace = true }'
manifest "$tree/crates/inner" '[workspace]' '[workspace.package]' 'version = "5.0.0"'
manifest "$tree/crates/inner/shared" '[package]' 'name = "shared"' 'version.workspace = true'
manifest "$tree/tests/shared" '[package]' "name = 'shared' # a fixture" 'version = "3.0.0"'
manifest "$tree/tests/shared-next" '[package]' 'name = "shared"' 'version = "4.0.0"'
manifest "$tree/crates/unversioned" '[package]' 'name = "unversioned"' '[dependencies.x]' 'version = "9.0.0"'
manifest "$tree/crates/user" '[dependencies.absent]' 'version = "1.0.0"' '[package]' 'name="user"' 'version="0.1.0"' '[[bin]]' 'name = "absent"'

finds "a crate is found before the one inside it, and past a hidden directory" order tool 1.0.0 ./crates/tool
finds "another version of the crate is told apart" order tool 2.0.0 ./crates/tool-next
finds "what a directory holds comes before the next directory" order twice 1.0.0 ./crates/tool/twice
finds "a crate that inherits its version is found in its place" order shared 3.0.0 ./crates/inherits
finds "a crate inherits the version of the nearest workspace" order shared 5.0.0 ./crates/inner/shared
finds "a crate that inherits another version is passed over" order shared 4.0.0 ./tests/shared-next
finds "a crate that inherits its version inline is found" order inline 3.0.0 ./crates/inherits-inline
finds "a crate with no version is 0.0.0" order unversioned 0.0.0 ./crates/unversioned
finds "only the name in [package] is the crate's" order user 0.1.0 ./crates/user
finds "a crate that is not there is refused, by name" order absent 1.0.0 "$root/order has no crate absent 1.0.0"

manifest "$root/single" '[package]' 'name = "single"' 'version = "1.0.0"'
finds "a crate at the root of the tree is found" single single 1.0.0 .

manifest "$root/apart" '[workspace]' 'members = []'
manifest "$root/apart/member" '[package]' 'name = "member"' 'version.workspace = true' 'workspace = "../other"'
finds "a crate whose workspace states no version is found by its name" apart member 1.0.0 ./member

manifest "$root/farther" '[workspace.package]' 'version = "1.0.0"'
manifest "$root/farther/inner" '[workspace]' 'exclude = ["member"]' '[workspace.package]' 'version = "2.0.0"'
manifest "$root/farther/inner/member" '[package]' 'name = "member"' 'version.workspace = true'
finds "a crate of a workspace farther away is found by its name" farther member 1.0.0 ./inner/member

# What the crates' own tables have in place of the workspace's.
tree=$root/workspace
manifest "$tree" '[workspace]' '[workspace.package]' 'edition = "2021"' '[package]' 'name = "top"' 'version = "1.0.0"'
manifest "$tree/below/member" '[package] # a member' 'name = "member"' 'version = "1.0.0"' 'edition.workspace = true'
manifest "$tree/stated" '[package]' 'name = "stated"' 'version = "1.0.0"' 'workspace = "../other"' '[lints]' 'workspace = true'
mkdir "$tree/below/member/src" "$tree/below/member/linked"
echo 'fn member() {}' > "$tree/below/member/src/lib.rs"
echo 'licence' > "$root/licence"
ln -s "$root/licence" "$tree/below/member/LICENSE"
ln -s "$root/licence" "$tree/below/member/linked/LICENSE"
ln -s "$root/absent" "$tree/below/member/absent"
mkdir -p "$tree/below/shared/deep/er"
echo 'shared' > "$tree/below/shared/a b.rs"
echo 'dotted' > "$tree/below/shared/.dotted"
echo 'deep' > "$tree/below/shared/deep/er/deep.rs"
ln -s "$root/licence" "$tree/below/shared/deep/LICENSE"
ln -s .. "$tree/below/shared/round"
ln -s ../../shared "$tree/below/member/src/shared"
# As the store has it.
chmod -R a-w "$tree"

# vendor.sh's part: the configuration the repositories are added to.
cat > "$root/vendor.sh" <<'VENDOR'
mkdir -p "$out/.cargo"
echo '# crates.io' > "$out/.cargo/config.toml"
VENDOR
cat > "$root/sources" <<'SOURCES'
https://example.invalid/single
https://example.invalid/workspace branch feature%2Fa%22b%25c%C3%A9
SOURCES
cat > "$root/crates" <<CRATES
1 $root/single single 1.0.0
2 $tree member 1.0.0
2 $tree stated 1.0.0
2 $tree top 1.0.0
CRATES
out=$root/out
mkdir "$out"
if ! left_out=$(cd "$root" && out=$out vendor=$root/vendor.sh findCrate=$here/find-crate.sh gitSourcesPath=$root/sources \
  gitCratesPath=$root/crates sh "$here/vendor-git.sh" 2>&1); then
  echo "$left_out"
  echo "not ok  vendor-git.sh failed"
  exit 1
fi

same "each repository is replaced by a directory of its own, and a ref is decoded" "$(cat "$out/.cargo/config.toml")" "# crates.io

[source.git-1]
git = \"https://example.invalid/single\"
replace-with = \"vendored-git-1\"

[source.vendored-git-1]
directory = '$out/git-1'

[source.git-2]
git = \"https://example.invalid/workspace\"
branch = \"feature/a\\\"b%c$(printf '\303\251')\"
replace-with = \"vendored-git-2\"

[source.vendored-git-2]
directory = '$out/git-2'"

same "a crate outside a workspace keeps its Cargo.toml" "$(cat "$out/git-1/single-1.0.0/Cargo.toml")" "$(cat "$root/single/Cargo.toml")"
same "a workspace that is a crate too keeps its Cargo.toml" "$(cat "$out/git-2/top-1.0.0/Cargo.toml")" "$(cat "$tree/Cargo.toml")"
same "a crate names the workspace above it" "$(cat "$out/git-2/member-1.0.0/Cargo.toml")" "[package] # a member
workspace = '$tree/.'
name = \"member\"
version = \"1.0.0\"
edition.workspace = true"
same "a crate that names its workspace names it from the tree" "$(cat "$out/git-2/stated-1.0.0/Cargo.toml")" "[package]
workspace = '$tree/./stated/../other'
name = \"stated\"
version = \"1.0.0\"
[lints]
workspace = true"
same "a crate has cargo's checksum file" "$(cat "$out/git-2/member-1.0.0/.cargo-checksum.json")" '{"files":{},"package":null}'
crate=$out/git-2/member-1.0.0
same "a crate has its files, and no link" "$(cd "$crate" && find . -type f | LC_ALL=C sort | tr '\n' ' ')$(find "$crate" -type l)" \
  "./.cargo-checksum.json ./Cargo.toml ./LICENSE ./linked/LICENSE ./src/lib.rs ./src/shared/.dotted ./src/shared/a b.rs ./src/shared/deep/LICENSE ./src/shared/deep/er/deep.rs "
same "a link in a crate becomes the file it leads to" "$(cat "$crate/LICENSE" "$crate/linked/LICENSE" "$crate/src/lib.rs")" "licence
licence
fn member() {}"
same "a link to a directory becomes the files in it" \
  "$(cat "$crate/src/shared/a b.rs" "$crate/src/shared/.dotted" "$crate/src/shared/deep/LICENSE" "$crate/src/shared/deep/er/deep.rs")" "shared
dotted
licence
deep"
same "what a link leads to is left out only where it is nothing, or a directory in one a link led to, and said so" \
  "$(grep -F "$tree/./below/member/./" <<< "$left_out" | sed "s|^$tree/||" | LC_ALL=C sort)" "./below/member/./absent leads to nothing and is left out
./below/member/./src/shared/round leads to no file and is left out"

exit "$failed"
