#!/usr/bin/env bash
# Check stage0-pe32's chain as a nova-nix builds it from this package set on
# Windows: from its 1,623-byte seed to kaem, one derivation per command of
# x86/mescc-tools-mini.cmd.  Each link has to be the file stage0-pe32's own CI
# builds with cmd.exe, byte for byte, and hex0 has to be the seed.  Then
# mescc-tools-extra's thirteen programs, built by those links, each run once,
# and kaem, mescc-tools and mescc-tools-extra as bin directories whose
# programs are executable in their NARs, with kaem.runCommand running scripts
# from them.
#
# CI runs it on x64 and on ARM64 Windows (Stage0 in .github/workflows/ci.yml).
# The arguments, the environment and the exit status below are the interface
# nova-nix's CI calls at the commit of this repository that it locks, so a
# change to one needs a matching change there.
#
# Usage: tests/stage0-windows.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable, with its share/ directory beside bin/
#             as a release archive lays them out, as a Windows or a bash path.
#             A relative path is taken from the working directory.  On ARM64
#             Windows it is the x64 build, which runs under the x64 emulator.
# Required environment:
#   CACHE_URL         the public cache's address
#   CACHE_PUBLIC_KEY  the key the cache signs with
#   RUNNER_TEMP       a directory for scratch files, as GitHub Actions sets
#                     it; the script removes what it made there, and warns
#                     when it cannot
# The script sets NIX_CONFIG to `substituters =`, so its builds have no
# substituter whatever the caller's environment holds or nova-nix's default
# names; only the sources step names the public cache, on its own command
# line.
#
# Run it in Git for Windows' bash, with pwsh on PATH, on a runner whose store
# holds nothing an earlier build left: a warm store would let nova-nix skip
# the work this checks.  The script runs in the repository root, whichever
# directory it is started in, and reads the working directory only to resolve
# a relative NOVA_NIX.  The builds use nova-nix's default store and no
# substituter, so they build what they check; every source the set fetches
# but Rust's is taken from the public cache first.
#
# Each check is a group of the log and a failure is an `::error::` annotation
# that names it.  Exits 0 when every check passed, and 1 when a check or a
# build failed, or when the argument or a variable above is missing.
#
# Needs bash 4 or later, which Git for Windows has.
set -euo pipefail

nova_nix=$(cygpath -u "${1:?the nova-nix executable}")
: "${CACHE_URL:?}" "${CACHE_PUBLIC_KEY:?}" "${RUNNER_TEMP:?}"

# A substituter, the caller's or nova-nix's default, would let the builds
# substitute what they check and stay green.  A plain assignment replaces
# both, and a --substituter flag still adds to the empty list.
export NIX_CONFIG='substituters ='

# The builds run from the repository's root, so a relative path to the
# executable, which cygpath has made a bash path, is made absolute here.  A bare
# name is found on PATH.
case $nova_nix in
  /*) ;;
  */*) nova_nix=$PWD/$nova_nix ;;
esac

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$(dirname "$here")" || exit 1

scratch=$(mktemp -d "$(cygpath -u "$RUNNER_TEMP")/stage0.XXXXXX")

# Runs on every exit and leaves the exit status as it was: scratch that cannot
# be removed is a warning, not a failure.  Errexit is off so that it finishes.
finish() {
  local status=$?
  set +e
  if ! rm -rf "$scratch"; then
    echo "::warning::could not remove $scratch"
  fi
  exit "$status"
}
trap finish EXIT

# The SHA-256 of each link as stage0-pe32's CI prints it for a81c837, the
# commit pkgs/by-name/st/stage0-pe32/sources.nix pins.  hex0's is the seed's
# own: the build already refuses any other hex0, since hex0 is fixed-output to
# it, and the check of the links reads the bytes from outside.
readonly LINK_HASHES='hex0 b9db7be0fed7770be9fca46b7aa551b611fc60eaf1112a053531aae14aa46742
hex1 889d18f1de1ffba70b2a8fa3915ed67b8ccff874fb20e63841cc5c301f890929
hex2 5b74721141d8788e8334d68016d9360928e5e17e8364485a7b69279b0c2f657d
catm b45fa38c731889344b37f91b124fddc643eb975b0d3b68bf6efbba07ed2e8c24
M0 62519c24170f747b9cf2b4514c5967a2cc068f1d485743fedba736c73eb0dcf1
cc_x86 a47b7cef346a2279c3aae684ad21d9316f04187730161997ab1a2a3a27b990e0
M2 9109ba7e5fb65553aff021eef4152c19c2b774e7972c9e23b0266b21f56d0db2
M1 ffa56be32281b490070b75ed1817d3d824bea884ae104c00b2052f7a94ec534f
hex2-new e6edb0b87c8ca89e3302e141beaf4ef9140f1a90d2362a75d45eb628eebb0c4f
kaem-unwrapped 6abd6689a9c5a79f7c4871267cecd3284b897e72701ed71064a5bc9f2cf2fd17'

# step TITLE COMMAND...: runs the command as a group of the log, and stops the
# script with the title in an annotation if the command fails.  Errexit is off
# around the command so that its status is read here, and a command that needs
# it sets it again, as the subshells below do.  Step is never called in a
# condition (`if step`, `step || ...`): bash ignores errexit inside whatever a
# condition runs, and a command's `set -e` does not bring it back.
step() {
  local title=$1 status
  shift
  echo "::group::$title"
  set +e
  "$@"
  status=$?
  set -e
  echo "::endgroup::"
  if [ "$status" -ne 0 ]; then
    echo "::error::$title failed with exit status $status"
    exit 1
  fi
}

# Every source the package set fetches but Rust's, from the public cache where
# it holds it, so the builds below fetch none.  They name no substituter, and
# the NIX_CONFIG above names none.
take_sources() (
  bash .github/cache/realise-sources.sh "$nova_nix" ci/ladder-sources.nix
)

# build prints the out path as its last stdout line.  Building a link builds
# the links below it, so each later build finds them valid.
build_chain() (
  set -euo pipefail
  for attr in hex0 hex1 hex2 catm M0 cc_x86 M2 M1 hex2-new kaem-unwrapped; do
    out=$("$nova_nix" build . -A "stage0-pe32.$attr" | tail -n 1)
    path=$(cygpath -u "$out")
    echo "$attr $path" >> "$scratch/links.txt"
  done
  cat "$scratch/links.txt"
)

links_are_stage0_pe32s() (
  set -euo pipefail
  status=0
  while read -r attr want; do
    path=$(awk -v attr="$attr" '$1 == attr { print $2 }' "$scratch/links.txt")
    got=$(sha256sum "$path" | cut -d ' ' -f 1)
    if [ "$got" = "$want" ]; then
      echo "$got  $attr"
    else
      echo "::error::$attr is $got, stage0-pe32 builds $want"
      status=1
    fi
  done <<< "$LINK_HASHES"
  exit "$status"
)

build_mescc_tools_extra() (
  set -euo pipefail
  for name in sha256sum match mkdir untar ungz unbz2 unxz catm cp chmod rm replace wrap; do
    out=$("$nova_nix" build . -A "stage0-pe32.mescc-tools-extra.$name" | tail -n 1)
    echo "$name $(cygpath -u "$out")" >> "$scratch/extra.txt"
  done
  cat "$scratch/extra.txt"
)

# Each program once, from its store path, on the fixtures in
# tests/ladder/mescc-tools-extra: hello.txt, one line, and that line packed
# four ways.  They were written on macOS, and the same commands write the same
# bytes again (Python 3's tarfile, Apple gzip 487, bzip2 1.0.8, xz 5.8.4):
#   printf 'stage0-pe32 builds mescc-tools-extra\n' > hello.txt
#   python3 -c 'import io, tarfile; d = open("hello.txt", "rb").read(); t = tarfile.open("hello.tar", "w", format=tarfile.USTAR_FORMAT); i = tarfile.TarInfo("files"); i.type = tarfile.DIRTYPE; i.mode = 0o755; t.addfile(i); i = tarfile.TarInfo("files/hello.txt"); i.size = len(d); i.mode = 0o644; t.addfile(i, io.BytesIO(d)); t.close()'
#   gzip -9n < hello.txt > hello.txt.gz
#   bzip2 -9 < hello.txt > hello.txt.bz2
#   xz -9 --check=crc64 < hello.txt > hello.txt.xz
# Each result is checked against a fixture, hello.txt's known SHA-256 or bytes
# the runner's own printf and cat write, never against another program under
# test.  rm, mkdir -p and untar exit 0 even when they fail, so their results
# are checked on disk.  chmod's exit status says only whether the file is
# there, since it ignores what chmod returns; what it does to a file is checked
# by the marks build below.  wrap bind-mounts /dev and /proc into the working
# directory to chroot there, so it stops at its first mount, which M2libc's
# Windows mount refuses.
mescc_tools_extra_runs() (
  set -euo pipefail
  declare -A tool
  while read -r name path; do tool[$name]=$path; done < "$scratch/extra.txt"
  run() { local name=$1; shift; "${tool[$name]}" "$@"; }
  status=0
  pass() { echo "ok    $1"; }
  fail() { echo "::error::$1"; status=1; }
  expect_exit() {
    local want=$1 code=0
    shift
    run "$@" || code=$?
    if [ "$code" = "$want" ]; then pass "$* exits $code"; else fail "$* exits $code, not $want"; fi
  }
  # cmp names the first byte that differs; the dumps show both files'
  # sizes and leading bytes, so a failure shows its cause.
  same() {
    if cmp "$1" "$2"; then
      pass "$3"
    else
      fail "$3: $2 is not $1"
      for file in "$1" "$2"; do
        echo "$file, $(wc -c < "$file") bytes:"
        od -A d -t x1 "$file" | head -n 8
      done
    fi
  }

  work="$scratch/mescc-tools-extra"
  mkdir "$work"
  cp tests/ladder/mescc-tools-extra/* "$work"
  cd "$work" || exit 1
  hello=1aa502522f8046e4c671fcff6da0e9bb3bbac2526fd653d93a71f98dd389b6ab

  code=0
  got=$(run sha256sum hello.txt) || code=$?
  if [ "$code" = 0 ] && [ "$got" = "$hello  hello.txt" ]; then pass "sha256sum: $got"; else fail "sha256sum exited $code and printed: $got"; fi
  printf '%s  hello.txt\n' "$hello" > hello.sha256
  expect_exit 0 sha256sum -c hello.sha256
  printf '%064d  hello.txt\n' 0 > wrong.sha256
  expect_exit 1 sha256sum -c wrong.sha256

  expect_exit 0 match same same
  expect_exit 1 match same other

  expect_exit 0 mkdir -p made/a/b
  if [ -d made/a/b ]; then pass "mkdir -p made/a/b made it"; else fail "mkdir -p made/a/b made nothing"; fi

  expect_exit 0 cp hello.txt copy.txt
  same hello.txt copy.txt "cp copies the bytes"
  expect_exit 0 catm twice.txt hello.txt hello.txt
  cat hello.txt hello.txt > twice-want.txt
  same twice-want.txt twice.txt "catm joins the bytes"
  expect_exit 0 replace --file hello.txt --match-on builds --replace-with built --output replaced.txt
  printf 'stage0-pe32 built mescc-tools-extra\n' > replaced-want.txt
  same replaced-want.txt replaced.txt "replace replaces"

  expect_exit 0 chmod 755 copy.txt
  expect_exit 1 chmod 755 missing.txt
  expect_exit 0 rm copy.txt
  if [ ! -e copy.txt ]; then pass "rm removed copy.txt"; else fail "rm left copy.txt"; fi

  expect_exit 0 untar --file hello.tar
  same hello.txt files/hello.txt "untar extracts files/hello.txt"
  expect_exit 0 ungz --file hello.txt.gz --output from-gz.txt
  same hello.txt from-gz.txt "ungz decompresses"
  expect_exit 0 unbz2 --file hello.txt.bz2 --output from-bz2.txt
  same hello.txt from-bz2.txt "unbz2 decompresses"
  expect_exit 0 unxz --file hello.txt.xz --output from-xz.txt
  same hello.txt from-xz.txt "unxz decompresses"

  mkdir wrapped
  cd wrapped || exit 1
  code=0
  said=$(run wrap "${tool[match]}" same same 2>&1) || code=$?
  if [ "$code" = 1 ] && [ "$said" = "Failed to mount directory dev/null" ]; then
    pass "wrap stops at its first mount"
  else
    fail "wrap exited $code and said: $said"
  fi
  exit "$status"
)

# kaem-unwrapped laying out kaem, mescc-tools and mescc-tools-extra as bin
# directories with mescc-tools-extra's mkdir, cp and chmod.  Each path is kept
# as Windows spells it too, for PowerShell.
build_bin_directories() (
  set -euo pipefail
  for attr in kaem mescc-tools mescc-tools-extra; do
    out=$("$nova_nix" build . -A "stage0-pe32.$attr" | tail -n 1)
    echo "$attr $(cygpath -u "$out")" >> "$scratch/bins.txt"
    echo "$attr $out" >> "$scratch/bins-windows.txt"
  done
  cat "$scratch/bins.txt"
)

# Each file of each bin directory is the program it was copied from, byte for
# byte.
bin_directories_hold_programs() (
  set -euo pipefail
  declare -A store
  while read -r attr path; do store[$attr]=$path; done < "$scratch/links.txt"
  while read -r name path; do store[mescc-tools-extra.$name]=$path; done < "$scratch/extra.txt"
  while read -r attr path; do store[$attr]=$path; done < "$scratch/bins.txt"
  status=0
  holds() {
    if cmp "${store[$1]}/bin/$2" "${store[$3]}"; then
      echo "ok    $1/bin/$2 is $3"
    else
      echo "::error::$1/bin/$2 is not $3"
      status=1
    fi
  }
  holds kaem kaem.exe kaem-unwrapped
  holds mescc-tools M2-Planet.exe M2
  holds mescc-tools M1.exe M1
  holds mescc-tools hex2.exe hex2-new
  for name in sha256sum match mkdir untar ungz unbz2 unxz catm cp chmod rm replace wrap; do
    holds mescc-tools-extra "$name.exe" "mescc-tools-extra.$name"
  done
  exit "$status"
)

# chmod 555 marks each program executable as the nova.exec stream beside it,
# which nova-nix reads as the bit.  PowerShell reads streams through Win32, and
# the check above has already found every program.
bin_directories_are_marked_executable() (
  set -euo pipefail
  cat > "$scratch/marks.ps1" << 'POWERSHELL'
$ErrorActionPreference = 'Stop'
$failed = 0
foreach ($line in Get-Content -LiteralPath $env:BINS_WINDOWS) {
  $attr, $path = $line -split ' ', 2
  foreach ($file in Get-ChildItem -LiteralPath (Join-Path $path 'bin') -File) {
    if (Get-Item -LiteralPath $file.FullName -Stream nova.exec -ErrorAction SilentlyContinue) {
      "ok    $attr/bin/$($file.Name) is marked executable"
    } else {
      "::error::$attr/bin/$($file.Name) is not marked executable"
      $failed++
    }
  }
}
if ($failed) { exit 1 }
POWERSHELL
  BINS_WINDOWS=$(cygpath -w "$scratch/bins-windows.txt") \
    pwsh -NoProfile -NonInteractive -File "$(cygpath -w "$scratch/marks.ps1")"
)

# tests/ladder/run-command.nix's marks is fixed-output to the NAR hash its tree
# has on POSIX, with bin/hello executable and hello.txt not, so it builds only
# if what chmod 555 marked registers as executable and what chmod 755 and then
# 644 left registers as not.
marked_file_is_executable_in_its_nar() (
  set -euo pipefail
  "$nova_nix" build tests/ladder/run-command.nix -A marks
)

# tests/ladder/run-command.nix: hello, written by writeText, and copies, a
# runCommand script that calls mkdir, cp and catm by bare name on hello's
# store path.  Each output is checked against bytes the runner's own printf
# and cat write.
run_command_runs_a_kaem_script() (
  set -euo pipefail
  build() { "$nova_nix" build tests/ladder/run-command.nix -A "$1" | tail -n 1; }
  hello=$(cygpath -u "$(build hello)")
  copies=$(cygpath -u "$(build copies)")
  work="$scratch/run-command"
  mkdir "$work"
  printf 'stage0-pe32 runs a kaem script\n' > "$work/hello.txt"
  cat "$work/hello.txt" "$work/hello.txt" > "$work/twice.txt"
  status=0
  same() {
    if cmp "$1" "$2"; then
      echo "ok    $3"
    else
      echo "::error::$3: $2 is not $1"
      status=1
    fi
  }
  same "$work/hello.txt" "$hello" "writeText writes the text"
  same "$work/hello.txt" "$copies/a/b/hello.txt" "mkdir -p and cp copy it into a/b"
  same "$work/twice.txt" "$copies/twice.txt" "catm joins it twice"
  exit "$status"
)

# kaem runs the script strict, so cp's failure stops it before the mkdir that
# would make the output, and the build fails with kaem's reason.  --verbose
# echoes each command kaem runs, so the mkdir is never echoed.
failing_command_fails_run_command() (
  set -euo pipefail
  log="$scratch/fails.log"
  code=0
  "$nova_nix" build tests/ladder/run-command.nix -A fails > /dev/null 2> "$log" || code=$?
  cat "$log"
  status=0
  fail() { echo "::error::$1"; status=1; }
  [ "$code" != 0 ] || fail "fails built"
  grep -Fqx 'Error opening source file missing.txt' "$log" || fail "cp did not report missing.txt"
  grep -Fqx 'Subprocess error 1' "$log" || fail "kaem did not report cp's exit status"
  grep -Fqx 'ABORTING HARD' "$log" || fail "kaem did not abort"
  if grep -Fq ' +> mkdir' "$log"; then fail "kaem ran the mkdir after cp failed"; fi
  exit "$status"
)

step "Take the sources from the public cache" take_sources
step "Build the chain" build_chain
step "Each link is the one stage0-pe32 builds" links_are_stage0_pe32s
step "Build mescc-tools-extra" build_mescc_tools_extra
step "mescc-tools-extra runs" mescc_tools_extra_runs
step "Build the bin directories" build_bin_directories
step "Each bin directory holds its programs" bin_directories_hold_programs
step "Each bin directory marks its programs executable" bin_directories_are_marked_executable
step "A file the build marks is executable in its NAR" marked_file_is_executable_in_its_nar
step "runCommand runs a kaem script" run_command_runs_a_kaem_script
step "A failing command fails runCommand" failing_command_fails_run_command
echo "the stage0 checks passed"
