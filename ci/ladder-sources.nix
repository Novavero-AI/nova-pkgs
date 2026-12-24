# The sources the seed ladder and the jobs that build on its toolchain need:
# sources.nix less rustPlatform's toolchain archives and the sources of
# cargo-auditable, which only Rust builds fetch.  The archives are about
# 226 MB, and the ladder's stages hand each stage's store on to the next, so
# listing them would carry them through every stage for builds that use none.
let
  pkgs = import ../default.nix { };

  rustSources = map (source: source.drvPath) (
    pkgs.rustPlatform.srcs ++ pkgs.cargo-auditable.srcs
  );
in
builtins.filter (source: !(builtins.elem source.drvPath rustSources)) (import ./sources.nix)
