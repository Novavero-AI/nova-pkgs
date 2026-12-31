# The names pkgs/by-name and pkgs/ladder give the package set, against
# ci/package-names.nix, the packages the public cache's workflow publishes,
# ci/source-built.nix, those the ladder's trust check reads, and ci/rungs.nix,
# the rungs the seed ladder builds and publishes.
let
  runTests = import ../lib/run-tests.nix;

  pkgs = import ../.. { };
  published = import ../../ci/package-names.nix;
  checked = map (package: package.name) (import ../../ci/source-built.nix);
  rungs = builtins.concatLists (builtins.attrValues (import ../../ci/rungs.nix));

  overlays = import ../../pkgs/top-level/directory-overlays.nix;
  byName = builtins.attrNames (overlays.byName pkgs { });
  ladder = builtins.attrNames (overlays.ladder pkgs { });

  # The attribute of the set that holds each rung, which is tinycc for
  # tinycc.boot0.libs.
  rungAttributes = map (rung: builtins.head (builtins.split "[.]" rung)) rungs;
in
runTests {
  "each package of pkgs/by-name is published by the public cache's workflow or by the ladder" = {
    expr = builtins.filter (name: !(builtins.elem name published || builtins.elem name rungs)) byName;
    expected = [ ];
  };

  "curl is published by the workflow, so a reading that finds no package does not pass" = {
    expr = builtins.elem "curl" published;
    expected = true;
  };

  "the ladder's trust check reads each of those packages but these three" = {
    expr = builtins.filter (name: !(builtins.elem pkgs.${name}.name checked)) published;
    expected = [
      "cargo-auditable"
      "nova-nix"
      "systemw"
    ];
  };

  "no name is in both pkgs/by-name and pkgs/ladder, where the ladder's would hide the other" = {
    expr = builtins.filter (name: builtins.elem name ladder) byName;
    expected = [ ];
  };

  "each directory of pkgs/ladder holds a rung ci/rungs.nix lists" = {
    expr = builtins.filter (name: !(builtins.elem name rungAttributes)) ladder;
    expected = [ ];
  };
}
