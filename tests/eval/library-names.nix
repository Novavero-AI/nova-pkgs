# pkgs/library-names.json, the package of each library name a CMake project
# uses: the name it gives find_package (cmake), the module it gives pkg-config
# and the name it gives the linker's -l (link).  A cmake name can be null: one
# CMake finds with the toolchain alone, for which a recipe needs no package.
# Whether the packages have these names is checked where they are built
# (tests/ladder/pkg-config.nix).
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;

  file = builtins.readFile ../../pkgs/library-names.json;
  names = builtins.fromJSON file;
  kinds = builtins.attrNames names;

  # The packages a project can take: a name for a package that is not in the
  # set, or for a rung of the ladder, is of no use to one.
  published = import ../../ci/package-names.nix;

  # The keys in the order the file has them, a line each.
  keys = builtins.concatMap (
    line:
    let
      key = builtins.match " *\"([^\"]*)\":.*" line;
    in
    if key == null then [ ] else key
  ) (text.lines file);
in
runTests {
  "it holds the names of these three kinds" = {
    expr = kinds;
    expected = [
      "cmake"
      "link"
      "pkg-config"
    ];
  };

  "each name is there once, and the names are sorted" = {
    expr = keys;
    expected = builtins.concatMap (kind: [ kind ] ++ builtins.attrNames names.${kind}) kinds;
  };

  "each name is a published package's, or a cmake name that is null" = {
    expr = builtins.concatMap (
      kind:
      let
        allowed = published ++ (if kind == "cmake" then [ null ] else [ ]);
        wrong = builtins.filter (name: !(builtins.elem names.${kind}.${name} allowed)) (
          builtins.attrNames names.${kind}
        );
      in
      map (name: "${kind} ${name}") wrong
    ) kinds;
    expected = [ ];
  };
}
