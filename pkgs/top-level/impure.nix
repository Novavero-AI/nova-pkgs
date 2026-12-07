# The entry's arguments and their defaults.
#
# nixpkgs' impure.nix fills config and overlays from the environment and the
# user's home directory when the caller gives none.  This set reads neither:
# config and overlays are what the caller passes, and an absent one is
# empty, so evaluating the set is pure.
{
  config ? { },
  overlays ? [ ],
}:
import ./default.nix { inherit config overlays; }
