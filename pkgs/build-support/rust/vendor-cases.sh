#!/usr/bin/env bash
# Shows vendor.sh laying out the crates of a lock, however many it unpacks at
# once, and failing where one of them does not unpack.
#
# Portable to bash 3.2, which macOS has.
#
# Usage: vendor-cases.sh
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/vendor.XXXXXX")
trap 'rm -rf "$root"' EXIT
failed=0

# same NAME ACTUAL EXPECTED
same() {
  if [ "$2" = "$3" ]; then
    echo "ok      $1"
  else
    printf 'not ok  %s\n  expected: %s\n  actual:   %s\n' "$1" "$3" "$2"
    failed=1
  fi
}

names="a b c d e"
for name in $names; do
  mkdir "$root/$name-1.0.0"
  echo "name = \"$name\"" > "$root/$name-1.0.0/Cargo.toml"
  tar -czf "$root/$name.crate" -C "$root" "$name-1.0.0"
  echo "$root/$name.crate $name-1.0.0 checksum-$name" >> "$root/crates"
done
echo 'version = 4' > "$root/Cargo.lock"

# vendor CORES LIST: prints vendor.sh's status, and leaves its output in
# $root/out and what it says in $root/errors.
vendor() {
  rm -rf "$root/out"
  status=0
  out=$root/out cratesPath=$2 lockFile=$root/Cargo.lock NIX_BUILD_CORES=$1 \
    sh "$here/vendor.sh" 2> "$root/errors" || status=$?
  echo "$status"
}

# laid_out: the name and the content of every file that is there.
laid_out() {
  (
    cd "$root/out"
    find . -type f | LC_ALL=C sort | while read -r file; do
      echo "== $file"
      cat "$file"
    done
  )
}

same "one crate at a time is laid out" "$(vendor 1 "$root/crates")" 0
expected=$(laid_out)
for name in $names; do
  same "a crate has its files and its checksum ($name)" "$(cat "$root/out/$name-1.0.0/Cargo.toml" "$root/out/$name-1.0.0/.cargo-checksum.json")" \
    "name = \"$name\"
{\"files\":{},\"package\":\"checksum-$name\"}"
done
for cores in 2 3 5 8; do
  same "$cores at once are laid out" "$(vendor $cores "$root/crates")" 0
  same "$cores at once give what one at a time gives" "$(laid_out)" "$expected"
done

: > "$root/none"
same "a lock without crates is laid out" "$(vendor 4 "$root/none")" 0

for cores in 0 '' many; do
  same "no number of crates to unpack at once fails the build ('$cores')" "$(vendor "$cores" "$root/crates")" 1
done

# The crate that fails is the first, a middle and the last one waited for.
echo 'not an archive' > "$root/broken.crate"
for name in a c e; do
  sed "s|^$root/$name.crate|$root/broken.crate|" "$root/crates" > "$root/broken"
  for cores in 1 5; do
    same "a crate that does not unpack fails the build ($name, $cores at once)" "$(vendor $cores "$root/broken")" 1
  done
done

# An archive cut short leaves the crate's directory behind, so that tar's own
# status is all that says so.
mkdir "$root/f-1.0.0"
echo 'name = "f"' > "$root/f-1.0.0/Cargo.toml"
head -c 100000 /dev/zero > "$root/f-1.0.0/data"
tar -cf "$root/f.tar" -C "$root" f-1.0.0/Cargo.toml f-1.0.0/data
head -c 50000 "$root/f.tar" | gzip > "$root/f.crate"
echo "$root/f.crate f-1.0.0 checksum-f" > "$root/short"
same "a crate cut short fails the build" "$(vendor 2 "$root/short")" 1
same "a crate cut short has left its directory" "$(cat "$root/out/f-1.0.0/Cargo.toml")" 'name = "f"'

# The last crate unpacks only once the first has failed.  vendor's output goes
# to a file, since a command substitution would itself wait for what vendor.sh
# leaves running.
mkdir "$root/slow"
cat > "$root/slow/tar" <<TAR
#!/bin/sh
case \$2 in */e.crate) sleep 1 ;; esac
exec "$(command -v tar)" "\$@"
TAR
chmod +x "$root/slow/tar"
sed "s|^$root/a.crate|$root/broken.crate|" "$root/crates" > "$root/broken"
PATH=$root/slow:$PATH vendor 5 "$root/broken" > "$root/status"
same "a crate that does not unpack fails the build beside a slow one" "$(cat "$root/status")" 1
same "nothing is still unpacked when the build ends" "$(cat "$root/out/e-1.0.0/Cargo.toml" 2>&1)" 'name = "e"'

exit "$failed"
