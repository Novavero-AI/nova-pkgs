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
# and NIX_BUILD_CORES, how many crates to unpack at once.
set -e

# With no lane to unpack them, the crates would be left out without a word.
if ! [ "$NIX_BUILD_CORES" -ge 1 ]; then
  echo "NIX_BUILD_CORES is '$NIX_BUILD_CORES', which is no number of crates to unpack at once" >&2
  exit 1
fi

mkdir -p "$out/.cargo"

# Unpacks the crates of one lane, the lines of the list that are LANE, counted
# from 0, in every NIX_BUILD_CORES of them.
#
# A directory source checks each crate against the checksum of its package
# alone: an empty list of file checksums opts out of checking the files
# one at a time, as cargo vendor writes for a crate it has changed.
unpackLane() {
  line=0
  while read -r archive crate checksum; do
    if [ $((line % NIX_BUILD_CORES)) -eq "$1" ]; then
      tar xzf "$archive" -C "$out"
      printf '{"files":{},"package":"%s"}\n' "$checksum" > "$out/$crate/.cargo-checksum.json"
    fi
    line=$((line + 1))
  done < "$cratesPath"
}

# Side by side, since Windows takes longer to make the files than tar to read
# them, and a project can have thousands.
lanes=
lane=0
while [ "$lane" -lt "$NIX_BUILD_CORES" ]; do
  unpackLane "$lane" &
  lanes="$lanes $!"
  lane=$((lane + 1))
done

# Every lane is waited for, also past one that failed, so that none still writes
# when the build ends.
failed=
for lane in $lanes; do
  wait "$lane" || failed=1
done
if [ -n "$failed" ]; then
  echo "a crate could not be unpacked" >&2
  exit 1
fi

# A literal string, in which a backslash of the path stands for itself.
cat > "$out/.cargo/config.toml" <<CONFIG
[source.crates-io]
replace-with = "vendored-sources"

[source.vendored-sources]
directory = '$out'
CONFIG

cp "$lockFile" "$out/Cargo.lock"
