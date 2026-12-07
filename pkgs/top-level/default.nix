# The Windows package set: a function of the set's configuration and the
# overlays applied to it, as nixpkgs' pkgs/top-level/default.nix is, and
# the set it makes, whose attributes are the packages.  The entry,
# impure.nix, supplies the defaults.
#
# Layout follows nixpkgs, from the repository root:
#
#   default.nix                           the entry, which imports impure.nix
#   lib/                                  callPackage and friends
#   pkgs/by-name/<shard>/<pname>/package.nix
#                                         one package per directory, shard =
#                                         the first two characters of <pname>
#   pkgs/stdenv/windows/seed/             the seed ladder's stdenv, on tools
#                                         built from the seed: mkDerivation,
#                                         setup.sh
#   pkgs/stdenv/windows/                  the package set's stdenv: the
#                                         seed stdenv's tools with the
#                                         ladder's native x86_64 toolchain,
#                                         through compiler and linker
#                                         wrappers
#   pkgs/build-support/rust/              rustPlatform: upstream's Rust
#                                         toolchain, linked by the ladder's
#                                         GCC, and buildRustPackage
#   pkgs/build-support/fetchurl/, fetchzip/
#                                         the fetchers
#   ci/unused-prebuilt.json               the prebuilt files in the source
#                                         archives that no build uses, each
#                                         with why: the builds that unpack
#                                         an archive remove its files, and
#                                         CI's trust check fails on a
#                                         prebuilt file the list lacks
#
# The set is a fixpoint: callPackage reads each package.nix's formal parameters
# and supplies them from the set being defined, so a package names its
# dependencies -- { stdenv, zlib }: ... -- rather than reaching across the tree
# with a relative import.  Nothing enumerates packages; adding one is adding a
# directory.
#
# The set is the by-name packages with the attributes below added, then each
# overlay in turn, and an overlay's final is the set with every overlay in.
# config is the set's configuration as pkgs.config, for a package to read.
{ config, overlays }:
let
  lib = import ../../lib;

  unusedPrebuiltList = builtins.fromJSON (builtins.readFile ../../ci/unused-prebuilt.json);

  core = final: _prev: {
    inherit lib config;
    callPackage = lib.callPackageWith final;

    stdenv = final.callPackage ../stdenv/windows { };
    seedStdenv = final.callPackage ../stdenv/windows/seed { };
    rustPlatform = final.callPackage ../build-support/rust { };
    fetchurl = import ../build-support/fetchurl;
    fetchzip = import ../build-support/fetchzip;

    # The files unused-prebuilt.json lists in a source, as its archive names
    # them, for each build that unpacks the archive to remove: none for a
    # source that is not a fetched archive or that the list does not name.
    unusedPrebuilt =
      src:
      if src ? outputHash then
        builtins.concatMap (
          group: if group.archive == src.name then group.paths else [ ]
        ) unusedPrebuiltList
      else
        [ ];
  };
in
lib.fix (
  builtins.foldl' (base: overlay: lib.extends overlay base) (_final: { }) (
    [
      (import ./by-name-overlay.nix)
      core
    ]
    ++ overlays
  )
)
