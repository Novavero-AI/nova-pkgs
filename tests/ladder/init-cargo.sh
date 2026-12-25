#!/usr/bin/env bash
# Look at each project in tests/ladder/init-cargo with init/cargo-look.nix, on
# Windows, and compare what it says that the project's build scripts need.
#
#   found    has crates that take SQLite and OpenSSL from the build and one that
#            builds a zlib of its own, and a build script that asks for a library
#            the set does not have, does without it, and runs nasm.  cargo runs that
#            one after OpenSSL's has passed, so the look that has the libraries is
#            the first to name nasm.  With nasm too, a look names nothing, and the
#            program runs from an empty directory with nothing but Windows' own
#            directories on PATH.
#   named    has a crate that links two libraries by their names and looks for
#            neither, so its build script runs where the crate is itself among the
#            finders, and nowhere else
#   brought  has that crate too, and has the libraries.  Its own build script names
#            the folder of one, and .cargo/config.toml that of the other, and a
#            library that is nowhere.  The script stops without what that of lz4-sys
#            tells it, which looks for nothing, and where the C of lz4-sys, which a
#            look does not need, was compiled
#   shimmed  has a build script that runs the C of lz4-sys, which it is built from,
#            and C of its own, asks for OpenSSL, goes on without it, and compiles a
#            file that includes its header
#   refused  has a build script that asks for a library the set does not have and
#            has cargo stop with an error, and a second package whose build script
#            stops for a reason of its own
#   broken   has a build script that does not compile, so nothing is asked for,
#            and the look says that cargo fails
#
# Usage: init-cargo.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable
#
# No set -e: a check that fails is the output, not a reason to stop before
# the rest have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
root=$(cygpath -m "$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)")
work=$(cygpath -m "$(mktemp -d)")
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
status=0

# recipe PROJECT INPUTS: the expression of the project's recipe, which has these
# attributes too.
recipe() {
  echo "let pkgs = import (/. + \"$root\") { }; in pkgs.rustPlatform.buildRustPackage {
    pname = \"$1\";
    version = \"0.0.0\";
    src = /. + \"$root/tests/ladder/init-cargo/$1\";
    cargoLock.lockFile = /. + \"$root/tests/ladder/init-cargo/$1/Cargo.lock\";
    $2
  }"
}

# look PROJECT INPUTS FILE [FINDER]: what a look at the recipe has in asked or
# stopped, with this crate among the finders.
look() {
  if ! "$nova_nix" eval --read-write-mode --raw --expr "
    (import (/. + \"$root/init/cargo-look.nix\") {
      version = 1;
      finders = [ \"pkg-config\" \"nasm-rs\" ${4:+\"$4\"} ];
      recipe = $(recipe "$1" "$2");
    }).$3
  " 2> "$work/log"; then
    echo "::error::$1 has no answer:" >&2
    tail -n 60 "$work/log" >&2
    echo "no answer"
  fi
}

# same LABEL WANTED GOT
same() {
  if [[ $3 == "$2" ]]; then
    echo "ok    $1: $3"
  else
    echo "::error::$1: wanted $2 and got $3"
    status=1
  fi
}

# crates TEXT: the crates whose build scripts stop, in what the look has of them.
crates() {
  sed -n 's/^error: failed to run custom build command for .\(.*\).$/\1/p' <<< "$1" | sort
}

tools='nativeBuildInputs = [ pkgs.pkg-config ];'
same "found needs" $'libsqlite3-sys\t0.41.0\tlink\tsqlite3
libsqlite3-sys\t0.41.0\tpkg-config\tsqlite3
openssl-sys\t0.9.119\tpkg-config\topenssl' "$(look found "$tools" asked)"
same "found stops at" "openssl-sys v0.9.119" "$(crates "$(look found "$tools" stopped)")"

libraries='buildInputs = [ pkgs.openssl pkgs.sqlite ];'
same "found needs, with its libraries" $'found\t0.0.0\tpkg-config\tnova-absent
found\t0.0.0\tprogram\tnasm' "$(look found "$tools $libraries" asked)"
same "found stops at, with its libraries" "found v0.0.0" "$(crates "$(look found "$tools $libraries" stopped)")"

inputs="nativeBuildInputs = [ pkgs.pkg-config pkgs.nasm ]; $libraries"
same "found needs, with its inputs" "" "$(look found "$inputs" asked)"
same "found stops at, with its inputs" "" "$(look found "$inputs" stopped)"
if out=$("$nova_nix" build --expr "$(recipe found "$inputs")" --no-link 2> "$work/log" | tail -n 1); then
  out=$(cygpath -m "$out")
  got=$(cd "$work/empty" && PATH=$(cygpath -u "$SYSTEMROOT")/System32 "$out/bin/found.exe" 2>&1 || echo "exit $?")
  same "found's program" "SQLite, OpenSSL, zlib, nasm" "$(sed -E 's/ [0-9][^,]*//' <<< "${got//$'\r'/}" | paste -sd, | sed 's/,/, /g')"
else
  echo "::error::found did not build:" >&2
  tail -n 60 "$work/log" >&2
  status=1
fi

same "named needs" $'pq-sys\t0.7.10\tlink\tlibpq
pq-sys\t0.7.10\tlink\tpq' "$(look named "$tools" asked pq-sys)"
same "named needs, by no finder" "" "$(look named "$tools" asked)"

same "brought needs" $'brought\t0.0.0\tlink\tnova-absent' "$(look brought "$tools" asked pq-sys)"
same "brought stops at" "" "$(look brought "$tools" stopped pq-sys)"

same "shimmed needs" $'shimmed\t0.0.0\tpkg-config\topenssl' "$(look shimmed "$tools" asked)"
same "shimmed stops at" "shimmed v0.0.0" "$(crates "$(look shimmed "$tools" stopped)")"
same "shimmed needs, with its library" "" "$(look shimmed "$tools $libraries" asked)"
same "shimmed stops at, with its library" "" "$(look shimmed "$tools $libraries" stopped)"

same "refused needs" $'refused\t0.0.0\tpkg-config\tnova-absent' "$(look refused "$tools" asked)"
same "refused says" $'error: failed to run custom build command for `other v0.0.0`
  a reason of its own
error: failed to run custom build command for `refused v0.0.0`
  nova-absent is not here' "$(look refused "$tools" stopped)"

same "broken needs" "" "$(look broken "$tools" asked)"
same "broken fails" "error: could not compile" "$(look broken "$tools" stopped | grep -o '^error: could not compile')"

exit "$status"
