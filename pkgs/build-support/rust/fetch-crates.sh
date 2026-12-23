# nova-nix: downloads the crates a source's Cargo.lock names into $out, as
# the archives crates.io serves, with a copy of the lock.
#
# Run by busybox-w32's sh as the builder of fetch-cargo-crates.nix's
# fixed-output derivation, which passes:
#   $src            the package's source, a directory or an archive
#   $cargo          cargo.exe, which RUSTC names a rustc for
#   $ancestorCheck  ancestor-cargo-config.sh
set -e

sh "$ancestorCheck" "$NIX_BUILD_TOP"

mkdir "$NIX_BUILD_TOP/source"
cd "$NIX_BUILD_TOP/source"
if [ -d "$src" ]; then
  cp -r "$src/." .
else
  tar xf "$src"
  cd ./*/
fi
chmod -R u+w .

if [ ! -f Cargo.lock ]; then
  echo "the source has no Cargo.lock, which cargoHash needs: pass buildRustPackage a lock of your own as cargoLock.lockFile" >&2
  exit 1
fi

# cargo fetches a git dependency into another place than a crate, and the
# vendor script knows crates alone.
if grep '^source = ' Cargo.lock | grep -vF '"registry+https://github.com/rust-lang/crates.io-index"' >&2; then
  echo "the source's Cargo.lock names the sources above, and only crates.io is supported" >&2
  exit 1
fi

export CARGO_HOME="$NIX_BUILD_TOP/cargo-home"
"$cargo" fetch --locked

mkdir -p "$out"
for crate in "$CARGO_HOME"/registry/cache/*/*.crate; do
  # A lock of the workspace's own packages alone has none.
  [ ! -f "$crate" ] || cp "$crate" "$out"
done
cp Cargo.lock "$out"
