# The packages that the ladder's trust check reads, as one list: packages.nix
# less the two that prebuilt programs are in or build.  nova-nix is the release
# for Windows, and upstream's rustc and cargo build cargo-auditable.  A new
# package is in it by being in pkgs/by-name.
let
  pkgs = import ../default.nix { };

  prebuilt = [
    "cargo-auditable"
    "nova-nix"
  ];
in
map (name: pkgs.${name}) (
  builtins.filter (name: !(builtins.elem name prebuilt)) (import ./package-names.nix)
)
