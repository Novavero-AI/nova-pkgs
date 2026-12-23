# nova-nix: runs vendor.sh over the crates fetch-crates.sh downloaded.
#
# Run by busybox-w32's sh as the builder of fetch-cargo-crates.nix's vendor
# derivation, which passes:
#   $crates  the directory of archives, with the Cargo.lock that names them
#   $vendor  vendor.sh
set -e

# The line vendor.sh reads for each crate: its archive, its directory name
# and its checksum.  In a lock the checksum is the last of a package's
# fields before its dependencies, and only a package with a source has one.
# awk reads the store path from the environment, since it would take the
# backslashes of one given with -v as escapes.
awk '
  { sub(/\r$/, ""); value = $3; gsub(/"/, "", value) }
  $1 == "name" { name = value }
  $1 == "version" { version = value }
  $1 == "checksum" {
    directory = name "-" version
    print ENVIRON["crates"] "/" directory ".crate", directory, value
  }
' "$crates/Cargo.lock" > "$NIX_BUILD_TOP/crates"

cratesPath="$NIX_BUILD_TOP/crates"
lockFile="$crates/Cargo.lock"
. "$vendor"
