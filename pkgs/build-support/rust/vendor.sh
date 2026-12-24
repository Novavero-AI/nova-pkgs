# nova-nix: lays out the crates of a Cargo.lock as a cargo directory source,
# in $out:
#   <name>-<version>/    each crate, unpacked, with the .cargo-checksum.json
#                        cargo reads
#   .cargo/config.toml   the source replacement that names $out
#   Cargo.lock           the lock the crates are those of
# cargo takes each directory that has a Cargo.toml for a crate, and passes over
# the other two.
#
# Run by busybox-w32's sh as the builder of import-cargo-lock.nix's
# derivation, which passes:
#   $cratesPath  a file with a line for each crate: its archive, its
#                directory name and its checksum
#   $lockFile    the Cargo.lock
set -e

mkdir -p "$out/.cargo"

# A directory source checks each crate against the checksum of its package
# alone: an empty list of file checksums opts out of checking the files
# one at a time, as cargo vendor writes for a crate it has changed.
while read -r archive crate checksum; do
  tar xzf "$archive" -C "$out"
  printf '{"files":{},"package":"%s"}\n' "$checksum" > "$out/$crate/.cargo-checksum.json"
done < "$cratesPath"

# A literal string, in which a backslash of the path stands for itself.
cat > "$out/.cargo/config.toml" <<CONFIG
[source.crates-io]
replace-with = "vendored-sources"

[source.vendored-sources]
directory = '$out'
CONFIG

cp "$lockFile" "$out/Cargo.lock"
