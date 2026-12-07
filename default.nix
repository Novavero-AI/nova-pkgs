# The Windows package set, as nixpkgs' default.nix is the entry to its own:
#
#   nova-nix build . -A hello
#   import ./. { overlays = [ (final: prev: { ... }) ]; }
#
# The arguments are config and overlays (pkgs/top-level/impure.nix).  An
# evaluator that lacks a builtin the set calls is refused here, naming it,
# in place of failing at the first package that calls it.
let
  minfeatures = import ./lib/minfeatures.nix;
in
if minfeatures.missing != [ ] then
  abort ''

    This version of Nix lacks builtins the Windows package set calls:

    ${builtins.concatStringsSep "\n" (map (feature: "  - ${feature.description}") minfeatures.missing)}
  ''
else
  import ./pkgs/top-level/impure.nix
