#!/usr/bin/env bash
# Fail unless pkgs.pc sets each file of a folder, one that is a link to a file
# among them, makes nothing of an empty folder in it, and refuses a link to a
# folder, naming it.
# The folder is made here: git keeps no empty folder, and a link in the
# repository could not be unpacked on a Windows without Developer Mode.
#
# Usage: pc-folder.sh NOVA_NIX
#   NOVA_NIX  the nova-nix executable, by its full path or a name on PATH
set -uo pipefail

nova_nix=${1:?the nova-nix executable}
# An evaluation reads no folder through a link, as macOS's /var is one.
work=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$work"' EXIT
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

# The paths that the folder sets, or why it is refused.
paths() {
  "$nova_nix" eval --strict --expr \
    "map (change: change.path) ((import ./default.nix { }).pc { files.app = /. + \"$work/app\"; }).changes" 2>&1
}

# expect LABEL TEXT: the paths, or the refusal, hold TEXT.
expect() {
  local out
  out=$(paths)
  if ! grep -qF -- "$2" <<< "$out"; then
    printf 'FAIL  %s: no line holds %s in:\n%s\n' "$1" "$2" "$out"
    exit 1
  fi
  printf 'ok    %s\n' "$1"
}

mkdir -p "$work/app/empty" "$work/elsewhere"
touch "$work/app/a.toml"
ln -s a.toml "$work/app/b.toml"
expect "pkgs.pc sets the files of a folder and makes nothing of an empty one" \
  '[ "app/a.toml" "app/b.toml" ]'

ln -s ../elsewhere "$work/app/linked"
expect "pkgs.pc refuses a link to a folder, naming it" \
  "pkgs.pc: files.\"app/linked\" is $work/app/linked, a link to a folder, or a folder that a cloud service keeps"
