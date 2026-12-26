#!/usr/bin/env bash
# Build tests/ladder/pkg-config.nix's checks and run what they make, on
# Windows: pkg-config's answers, and the programs cmake built with them, each
# from an empty directory with nothing but Windows' own directories on PATH,
# so that each finds its DLLs by the store paths the fixup wrote.
#
# Usage: pkg-config.sh NOVA_NIX [cases]
#   NOVA_NIX  the nova-nix executable
#   cases     run only the cases, the check of zlib's own .pc file and zlib's
#             program linked by gcc, which need no cmake: what the ladder's
#             Stdenv job runs, which has no time to build cmake, curl, SDL2
#             and OpenSSL.  CI's Packages job and the public cache's workflow
#             run every check (.github/actions/packages).
#
# No set -e: a check that fails is the output, not a reason to stop before
# the rest have run.
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
nix=tests/ladder/pkg-config.nix
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root" || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
status=0

# output_of ATTR: builds it, and prints its path.
output_of() {
  local out
  if ! out=$("$nova_nix" build "$nix" -A "$1" 2> "$work/log" | tail -n 1); then
    echo "::error::$1 did not build:" >&2
    tail -n 60 "$work/log" >&2
    return 1
  fi
  cygpath -m "$out"
}

# run LABEL ATTR PROGRAM PATTERN: builds ATTR and runs its PROGRAM, whose
# output, less the carriage return the C library ends a line with, is to match
# the extended regular expression PATTERN whole.
run() {
  local out got
  out=$(output_of "$2") || {
    status=1
    return
  }
  got=$(cd "$work/empty" && PATH=$(cygpath -u "$SYSTEMROOT")/System32 "$out/bin/$3.exe" 2>&1 || echo "exit $?")
  got=${got//$'\r'/}
  if [[ $got =~ ^($4)$ ]]; then
    echo "ok    $1: $got"
  else
    echo "::error::$1: wanted $4 and got $got"
    status=1
  fi
}

checks=(cases zlib-pc)
[[ ${2-} == cases ]] || checks+=(packages)
for check in "${checks[@]}"; do
  if out=$(output_of "$check"); then
    echo "ok    $check: $(tail -n 1 "$out")"
  else
    status=1
  fi
done
run "zlib, linked by gcc" zlib-gcc zlib 'zlib 1\.3\.2, built for 1\.3\.2'

[[ ${2-} == cases ]] && exit "$status"

if ! out=$(output_of names); then
  status=1
elif diff pkgs/library-names.json "$out"; then
  echo "ok    names"
else
  echo "::error::pkgs/library-names.json is not what the packages install, which is:"
  cat "$out"
  status=1
fi

number='[0-9]+\.[0-9]+(\.[0-9]+)?'
# OpenSSL's DLLs are to be the package's, in the store, and not others of their
# names, which many programs for Windows bring.
bin="[^ ]*[\\/]nix[\\/]store[\\/][0-9a-z]{32}-openssl-${number}[\\/]bin"
openssl="$number, built for $number, TLSv1\.3 with [A-Z0-9_]+, from"
openssl+=" ${bin}[\\/]libssl-3-x64\.dll ${bin}[\\/]libcrypto-3-x64\.dll"
for build in "" -ninja; do
  run "zlib$build" "zlib$build" zlib "zlib ($number), built for $number"
  run "libpng$build" "libpng$build" libpng "libpng $number, built for zlib $number"
  run "brotli$build" "brotli$build" brotli "brotli $number"
  run "curl$build" "curl$build" curl "libcurl $number, Schannel, zlib $number, brotli/$number"
  run "sdl2$build" "sdl2$build" sdl2 "SDL $number, built for $number"
  run "openssl$build" "openssl$build" openssl "$openssl"
done
run "libcurl.a, with --static's flags" static curl-static \
  "libcurl $number, Schannel, zlib $number, brotli/$number"
run "the static libraries" static-libraries static-libraries \
  "brotli [0-9a-f]+, bzip2 $number, [^,]*, cJSON $number, libpng $number, lz4 $number, sqlite $number, xz $number, zlib $number, zstd $number"

exit "$status"
