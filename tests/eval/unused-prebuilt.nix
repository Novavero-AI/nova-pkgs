# ci/unused-prebuilt.json, the prebuilt files in the source archives that no
# build uses, as a list: groups of one archive, why its files are unused and
# their paths.  The list is pinned by its shape and by its archives with how
# many files each, so that a change to it shows here as well as in the list.
# tests/graph/unused-prebuilt.nix holds the package set's builds to it, and
# CI's trust check holds it to the prebuilt files trust finds.
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;

  document = builtins.fromJSON (builtins.readFile ../../ci/unused-prebuilt.json);

  # A group is exactly an archive, why and its paths, none of them empty.
  isGroup =
    item:
    builtins.isAttrs item
    && builtins.attrNames item == [
      "archive"
      "paths"
      "why"
    ]
    && builtins.isString item.archive
    && builtins.isString item.why
    && builtins.isList item.paths
    && builtins.all builtins.isString item.paths
    && item.archive != ""
    && item.why != ""
    && item.paths != [ ];

  # What the tests below read, which is nothing of a list that is not one.
  groups = if builtins.isList document then builtins.filter isGroup document else [ ];
  archives = text.unique (map (group: group.archive) groups);
  pathsOf =
    archive:
    builtins.concatMap (group: if group.archive == archive then group.paths else [ ]) groups;
  allPaths = builtins.concatMap (group: group.paths) groups;

  # A path is printable ASCII without white space, which the stdenvs split
  # the list at.
  printable = path: builtins.match "[!-~]*" path != null;

  # Why a path the list names is not one an archive could name and both
  # unpackers read the same way, or null: a file under the archive's
  # top-level directory, by a relative path of ASCII with no white space and
  # no empty, . or .. component.
  fault =
    path:
    let
      components = builtins.filter builtins.isString (builtins.split "/" path);
    in
    if !(printable path) then
      "is not printable ASCII without whitespace"
    else if text.hasPrefix "/" path then
      "is absolute"
    else if builtins.any (component: builtins.elem component [ "" "." ".." ]) components then
      "has an empty, . or .. component"
    else if builtins.length components < 2 then
      "is not under a top-level directory"
    else
      null;

  duplicated = list: builtins.filter (item: builtins.length (builtins.filter (other: other == item) list) > 1) (text.unique list);
in
runTests {
  "the list is groups of an archive, why its files are unused and their paths" = {
    expr = {
      isList = builtins.isList document;
      notGroups = if builtins.isList document then builtins.filter (item: !(isGroup item)) document else [ ];
    };
    expected = {
      isList = true;
      notGroups = [ ];
    };
  };

  "it lists these archives, with these many files in each" = {
    expr = map (archive: [
      archive
      (builtins.length (pathsOf archive))
    ]) archives;
    expected = [
      [ "Vulkan-Loader-1.4.370.0.tar.gz" 8 ]
      [ "binutils-2.41.tar.xz" 7 ]
      [ "binutils-with-gold-2.46.tar.bz2" 7 ]
      [ "cmake-4.5.0.tar.gz" 11 ]
      [ "gcc-10.4.0.tar.xz" 53 ]
      [ "gcc-16.2.0.tar.xz" 57 ]
      [ "gcc-core-4.6.4.tar.gz" 4 ]
      [ "nasm-3.02.tar.xz" 28 ]
      [ "stage0-pe32-bf8befe.tar.gz" 1 ]
    ];
  };

  "each path is a file under its archive's top-level directory, by a path both unpackers read" = {
    expr = builtins.filter (found: found.fault != null) (
      map (path: { inherit path; fault = fault path; }) allPaths
    );
    expected = [ ];
  };

  "no file is listed twice" = {
    expr = duplicated allPaths;
    expected = [ ];
  };

  "each group says why its files are unused, once" = {
    expr = builtins.filter (
      archive: duplicated (map (group: group.why) (builtins.filter (group: group.archive == archive) groups)) != [ ]
    ) archives;
    expected = [ ];
  };
}
