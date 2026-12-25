# init/cargo-look.nix, of what it answers with no build.  tests/ladder/init-cargo.sh
# runs the look itself.
let
  runTests = import ../lib/run-tests.nix;
  look = version: import ../../init/cargo-look.nix { inherit version; recipe = null; finders = [ ]; };
in
runTests {
  "a look has the names that the set installs" = {
    expr = (look 1).names;
    expected = builtins.fromJSON (builtins.readFile ../../pkgs/library-names.json);
  };

  "a look of a version that the set does not answer is refused" = {
    expr = look 2;
    expected.refusal = "the package set answers version 1 of a look at a Cargo project, and this nova-nix asks for version 2";
  };
}
