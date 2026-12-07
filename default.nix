# The Windows package set, as nixpkgs' default.nix is the entry to its own:
#
#   nova-nix build . -A hello
#   import ./. { overlays = [ (final: prev: { ... }) ]; }
#
# The arguments are config and overlays (pkgs/top-level/impure.nix).
import ./pkgs/top-level/impure.nix
