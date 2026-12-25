# pkgs/library-names.json, the package of each library name a CMake or a Cargo
# project uses: the name it gives find_package (cmake), the module it gives
# pkg-config, the name it gives the linker's -l (link), and that of a program's
# file, which it runs or gives find_program (program).  tests/ladder/pkg-config.nix
# writes the file where the packages are built.  find-module-names.nix has the
# cmake names that no package installs, null for one that needs no package.
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;

  file = builtins.readFile ../../pkgs/library-names.json;
  names = builtins.fromJSON file;
  kinds = builtins.attrNames names;
  modules = import ../../pkgs/find-module-names.nix;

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
  "it holds the names of these four kinds" = {
    expr = kinds;
    expected = [
      "cmake"
      "link"
      "pkg-config"
      "program"
    ];
  };

  "each name is there once, and the names are sorted" = {
    expr = keys;
    expected = builtins.concatMap (kind: [ kind ] ++ builtins.attrNames names.${kind}) kinds;
  };

  "each name is a published package's, or a module's that is null" = {
    expr = builtins.filter (package: !(builtins.elem package published)) (
      builtins.concatMap (kind: builtins.attrValues names.${kind}) kinds
      ++ builtins.filter (package: package != null) (builtins.attrValues modules)
    );
    expected = [ ];
  };
}
