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
#   pkgs/ladder/<rung>/package.nix        the seed ladder's rungs, one per
#                                         directory, but for the four a
#                                         project may use as well, which
#                                         are in by-name: bash, dllpath,
#                                         gnumake-native, makeBinaryWrapper
#   pkgs/stdenv/windows/seed/             the seed ladder's stdenv, on tools
#                                         built from the seed: mkDerivation,
#                                         setup.sh
#   pkgs/stdenv/windows/bootstrap/        the stdenv that builds bash: the
#                                         seed stdenv's tools with the
#                                         ladder's native x86_64 toolchain,
#                                         through compiler and linker
#                                         wrappers, run by busybox's sh
#   pkgs/stdenv/windows/                  the package set's stdenv, as
#                                         nixpkgs' generic stdenv is: bash
#                                         runs every build, sourcing
#                                         nixpkgs' setup.sh
#   pkgs/test/                            tests: the programs that test the
#                                         set, one per directory
#   pkgs/build-support/rust/              rustPlatform: upstream's Rust
#                                         toolchain, linked by the ladder's
#                                         GCC, and buildRustPackage
#   pkgs/build-support/fetchurl/, fetchzip/
#                                         the fetchers
#   pc/                                   pkgs.pc: the settings of a user's PC,
#                                         and the plan made from them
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
# The set is by-name's packages and the ladder's rungs with the attributes
# below added, then each overlay in turn, and an overlay's final is the set
# with every overlay in.
# config is the set's configuration as pkgs.config, for a package to read.
{ config, overlays }:
let
  lib = import ../../lib;
  directoryOverlays = import ./directory-overlays.nix;

  unusedPrebuiltList = builtins.fromJSON (builtins.readFile ../../ci/unused-prebuilt.json);

  core = final: _prev: {
    inherit lib config;
    # The whole set, for a package that hands it on, as systemw does to the
    # modules of a configuration.
    pkgs = final;
    callPackage = lib.callPackageWith final;

    stdenv = final.callPackage ../stdenv/windows { };
    bootstrapStdenv = final.callPackage ../stdenv/windows/bootstrap { };
    seedStdenv = final.callPackage ../stdenv/windows/seed { };

    # The stdenv's builder is bash and its make is gnumake-native, so bash
    # and gnumake-native are built by the bootstrap stdenv, whose builder is
    # busybox's sh and whose make is gnumake.
    bash = final.callPackage ../by-name/ba/bash/package.nix { stdenv = final.bootstrapStdenv; };
    dllpath = final.callPackage ../by-name/dl/dllpath/package.nix { stdenv = final.bootstrapStdenv; };
    gnumake-native = final.callPackage ../by-name/gn/gnumake-native/package.nix {
      stdenv = final.bootstrapStdenv;
    };

    tests = final.callPackage ../test { };

    rustPlatform = final.callPackage ../build-support/rust { };
    fetchurl = import ../build-support/fetchurl;
    fetchzip = import ../build-support/fetchzip;

    # The settings of a user's PC, as the plan `nova-nix pc` applies.
    pc = import ../../pc;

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
      directoryOverlays.byName
      directoryOverlays.ladder
      core
    ]
    ++ overlays
  )
)
