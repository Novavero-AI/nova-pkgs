# Every source the package set fetches, as one list: each package's `srcs`,
# the fixed-output derivations it is built from.
#
# A package names its sources inside its build script, where no walk over
# attributes finds them, as nixpkgs' maintainers/scripts/find-tarballs.nix
# walks: so each package states them in `srcs`, and the test suite checks
# this list against the fetches in the closure of every derivation in the
# set.  A source is listed once however many packages state it, as the rungs
# that build one archive for different targets do.  CI realises the list to
# publish each source to the public cache.
let
  pkgs = import ../default.nix { };

  srcsOf =
    name:
    let
      package = pkgs.${name};
    in
    if builtins.isAttrs package then package.srcs or [ ] else [ ];

  # The derivations of a list, each once: genericClosure keeps the first item
  # of a key.
  unique =
    list:
    map (item: item.source) (builtins.genericClosure {
      startSet = map (source: {
        key = source.drvPath;
        inherit source;
      }) list;
      operator = _item: [ ];
    });
in
unique (builtins.concatMap srcsOf (builtins.attrNames pkgs))
