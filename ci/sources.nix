# Every source the package set fetches, as one list: each package's `srcs`,
# the fixed-output derivations it is built from, each named once however
# many packages are built from it, as nushell and nushell-minimal are from
# the same source and crates.
#
# A package names its sources inside its build script, where no walk over
# attributes finds them, as nixpkgs' maintainers/scripts/find-tarballs.nix
# walks: so each package states them in `srcs`, and the test suite checks
# this list against the fetches in the closure of every derivation in the
# set.  CI realises the list to publish each source to the public cache.
let
  pkgs = import ../default.nix { };

  srcsOf =
    name:
    let
      package = pkgs.${name};
    in
    if builtins.isAttrs package then package.srcs or [ ] else [ ];

  # A source under the derivation that fetches it, which makes two the same.
  keyed = source: {
    name = builtins.unsafeDiscardStringContext source.drvPath;
    value = source;
  };
in
builtins.attrValues (
  builtins.listToAttrs (map keyed (builtins.concatMap srcsOf (builtins.attrNames pkgs)))
)
