# The attributes of ../default.nix that the public cache's workflow publishes:
# every derivation of pkgs/by-name that is not a rung of the seed ladder,
# whose outputs the ladder publishes (rungs.nix).  A new package is in it by
# being in pkgs/by-name.
let
  pkgs = import ../default.nix { };

  rungs = builtins.concatLists (builtins.attrValues (import ./rungs.nix));

  byName = builtins.attrNames ((import ../pkgs/top-level/directory-overlays.nix).byName pkgs { });

  # Only a derivation has an output to publish.
  isPublished = name: !(builtins.elem name rungs) && (pkgs.${name}.type or null) == "derivation";
in
builtins.filter isPublished byName
