# The packages the public cache's workflow publishes, as one list: every
# derivation of pkgs/by-name that is not a rung of the seed ladder, whose
# outputs the ladder publishes (rungs.nix).  A new package is in it by being
# in pkgs/by-name.
let
  pkgs = import ../default.nix { };

  rungs = builtins.concatLists (builtins.attrValues (import ./rungs.nix));

  byName = builtins.attrNames (import ../pkgs/top-level/by-name-overlay.nix pkgs { });

  # A by-name attribute such as tinycc holds several rungs and is no
  # derivation itself.
  isPublished = name: !(builtins.elem name rungs) && (pkgs.${name}.type or null) == "derivation";
in
map (name: pkgs.${name}) (builtins.filter isPublished byName)
