# ci/unused-prebuilt.json against the package set: each build in the set that
# unpacks a listed archive removes exactly the archive's files.  The unpack
# phase of the stdenv, the bootstrap stdenv and the seed stdenv removes those
# in unusedPrebuilt, and builtin:unpack those in omit.  CI's trust check
# holds the list to the prebuilt files trust finds; this holds the builds to
# the list.  tests/eval/unused-prebuilt.nix holds the list to its form and
# its archives.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  groups = builtins.fromJSON (builtins.readFile ../../ci/unused-prebuilt.json);
  archives = g.unique (map (group: group.archive) groups);
  pathsOf =
    archive: builtins.concatMap (group: if group.archive == archive then group.paths else [ ]) groups;

  packages = builtins.filter (g.hasPrefix "pkgs.") g.targetKeys;
  built = g.needed packages;

  # Each fetch's output, as a derivation names it in src or srcs, with the
  # fetch's name, the archive's name.
  fetched = builtins.listToAttrs (
    map (drv: {
      name = drv.env.out;
      value = drv.name;
    }) (builtins.filter (drv: drv.builder == "builtin:fetchurl") built)
  );

  # builtin:unpack names its archives in srcs and what it leaves out in omit;
  # a stdenv build names its archive in src and what its unpack phase removes
  # in unusedPrebuilt.
  keysOf =
    drv:
    if drv.builder == "builtin:unpack" then
      {
        sources = "srcs";
        removed = "omit";
      }
    else
      {
        sources = "src";
        removed = "unusedPrebuilt";
      };

  # Each build that unpacks a fetched archive: the archive's name, the
  # derivation's name, and the files the build removes, or null where it
  # removes none by either variable.
  unpacks = builtins.concatMap (
    drv:
    let
      keys = keysOf drv;
      removed = if drv.env ? ${keys.removed} then g.words drv.env.${keys.removed} else null;
    in
    if drv.env ? ${keys.sources} then
      map
        (archive: {
          inherit archive removed;
          name = drv.name;
        })
        (
          builtins.concatMap (path: if fetched ? ${path} then [ fetched.${path} ] else [ ]) (
            g.words drv.env.${keys.sources}
          )
        )
    else
      [ ]
  ) built;
in
runTests {
  "each build that unpacks a listed archive removes exactly its files" = {
    expr = builtins.filter (
      unpack: builtins.elem unpack.archive archives && unpack.removed != pathsOf unpack.archive
    ) unpacks;
    expected = [ ];
  };

  "a build that unpacks an archive the list does not name removes nothing" = {
    expr = builtins.filter (
      unpack:
      !(builtins.elem unpack.archive archives) && unpack.removed != null && unpack.removed != [ ]
    ) unpacks;
    expected = [ ];
  };

  "a build in the set unpacks each listed archive" = {
    expr = builtins.filter (
      archive: !(builtins.elem archive (map (unpack: unpack.archive) unpacks))
    ) archives;
    expected = [ ];
  };
}
