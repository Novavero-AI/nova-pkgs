#!/usr/bin/env bash
# Check GNU Hello, built by a nova-nix on Windows through this package set's
# real stdenv (genericBuild, setup.sh) on the native toolchain the public
# cache holds, and run.  GNU Hello is the smallest thing that exercises a
# real mkDerivation package, which driving cmd.exe directly is not.  The
# build is tests/ladder/stdenv.nix's hello, the package set's own with
# allowSubstitutes off, so the public cache serves every input of Hello
# (the stdenv's busybox-w32 and GNU make among them) and never Hello itself.
#
# The seed ladder's runs on main publish the toolchain, and building it from
# the seed takes hours, so it is taken from the cache.  The ladder builds the
# native x86_64 toolchain from every stage before it, so a change to any rung
# under it alters the toolchain's rungs, and the cache lacks them until the
# ladder on main publishes them.  The change may be to this package set or to
# the nova-nix that builds it.  While the cache lacks a rung, the script says
# so in a `::notice::`, builds no Hello and exits 0.  Bash, the bootstrap
# stdenv's wrappers it is built with and the stdenv's own wrappers and
# derivation take the cache's where a change leaves them alone, and are built
# here where it alters them.
#
# CI runs it as E2E (stdenv hello) in .github/workflows/ci.yml.  The
# arguments, the environment and the exit status below are the interface
# nova-nix's CI calls at the commit of this repository that it locks, so a
# change to one needs a matching change there.
#
# Usage: tests/hello-windows.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable, with its share/ directory beside bin/
#             as a release archive lays them out, as a Windows or a bash path.
#             A relative path is taken from the working directory.
# Required environment:
#   CACHE_URL         the public cache's address
#   CACHE_PUBLIC_KEY  the key the cache signs with
#   RUNNER_TEMP       a directory for scratch files, as GitHub Actions sets
#                     it; the script removes what it made there, and warns
#                     when it cannot
# The script sets its own NIX_CONFIG: `substituters =` until the sources are
# taken, then one that names the public cache for every build after them, so
# no substituter comes from the caller's environment or nova-nix's default.
#
# Run it in Git for Windows' bash, on a runner whose store holds nothing an
# earlier build left: a warm store would let nova-nix skip the work this
# checks, and the line that says Hello itself was built is required.  The
# script runs in the repository root, whichever directory it is started in,
# and reads the working directory only to resolve a relative NOVA_NIX.  On
# GitHub's runners the root is on D: while the store is anchored on C:, which
# exercises canonical /nix/store text rendered through the store directory.
#
# Each check is a group of the log and a failure is an `::error::` annotation
# that names it.  A failure also prints the first entries of the stores on C:
# and D:.  Exits 0 when Hello built and ran, and when the cache lacks a rung
# of the toolchain so that none was built, and 1 when a check or a build
# failed, or when the argument or a variable above is missing.
#
# Needs bash 4 or later, which Git for Windows has.
set -euo pipefail

# Sets nova_nix, scratch, NO_SUBSTITUTER and NIX_CONFIG, defines step,
# take_sources and name_the_public_cache, and moves to the repository's root.
# shellcheck source=tests/lib/windows-check.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/windows-check.sh"

# shellcheck source=.github/cache/realised-lines.sh
source .github/cache/realised-lines.sh

# The first entries of the store on each drive, which show a store anchored
# on the wrong one.
on_failure() {
  local dir
  echo "::group::Diagnose store layout on failure"
  for dir in C:/nix/store D:/nix/store; do
    echo "== $dir =="
    if [ -d "$dir" ]; then
      # Only a person reads the names.
      # shellcheck disable=SC2012
      ls "$dir" | head -n 10
    else
      echo "(absent)"
    fi
  done
  echo "::endgroup::"
}

# substitute-rungs.sh, asked to defer, says whether the cache holds the whole
# native toolchain in the `held` it writes to GITHUB_OUTPUT, which here is a
# file of the script's own, created empty beforehand so that a verdict it
# fails to write is read as none.
take_toolchain() (
  GITHUB_OUTPUT="$scratch/outputs" bash .github/cache/substitute-rungs.sh "$nova_nix" native-x86_64 defer
)

take_wrappers() (
  local stage
  for stage in bash stdenv; do
    bash .github/cache/substitute-rungs.sh "$nova_nix" "$stage" build
  done
)

# Hello's derivation forbids substitutes, so nova-nix builds it here even
# where the cache holds it, and the line that says so is required: a Hello
# served from the cache would arrive with no build at all.
build_hello() (
  set -euo pipefail
  log="$scratch/hello-build.log"
  if ! out=$("$nova_nix" build tests/ladder/stdenv.nix -A hello 2> "$log" | tail -n 1); then
    cat "$log"
    echo "::error::nova-nix build failed"
    exit 1
  fi
  cat "$log"
  # The line names Hello's derivation, or Hello under the tag, and may end in
  # the carriage return of Windows' text mode.
  grep -E "$BUILD_LINE" "$log" | grep -E "(/[^/-]*-hello\.drv'.*|[[:space:]]hello[[:space:]]*)$" > /dev/null || {
    echo "::error::hello was not built here"
    exit 1
  }
  echo "out path: $out"
  # configure is given --prefix=$out, so make install lands the binary
  # under bin/, not at the output root.
  hello="$(cygpath -u "$out")/bin/hello.exe"
  [ -f "$hello" ] || { echo "::error::no bin/hello.exe in $out"; exit 1; }
  # hello.exe ends its line with a carriage return, as a native
  # Windows program does.
  got=$("$hello" | tr -d '\r')
  echo "output: $got"
  [ "$got" = "Hello, world!" ] || { echo "::error::unexpected hello output: $got"; exit 1; }
)

step "Take the sources from the public cache" take_sources
step "Name the public cache as a substituter" name_the_public_cache
: > "$scratch/outputs"
step "Take the native toolchain from the public cache" take_toolchain

held=$(sed -n 's/^held=//p' "$scratch/outputs")
case $held in
  true)
    step "Take bash and the stdenv from the public cache, or build them" take_wrappers
    step "Build hello through the real stdenv" build_hello
    echo "hello built through the real stdenv"
    ;;
  false)
    echo "::notice::no Hello was built here, since the native toolchain is not all in the public cache"
    ;;
  *)
    echo "::error::substitute-rungs.sh did not say whether the public cache holds the native toolchain: held is '$held'"
    exit 1
    ;;
esac
