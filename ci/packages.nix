# The packages the public cache's workflow publishes, as one list: the
# derivations package-names.nix names.
let
  pkgs = import ../default.nix { };
in
map (name: pkgs.${name}) (import ./package-names.nix)
