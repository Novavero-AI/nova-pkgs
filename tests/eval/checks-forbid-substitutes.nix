# The checks under tests/ladder that the ladder's CI jobs build, each of which
# has to forbid substitutes: CI publishes what it builds on main, and a check
# whose output a cache held would be downloaded where it is meant to run,
# and would test nothing while its job stayed green.  The one attribute that
# may be substituted is run-command.nix's hello, a file writeText writes,
# which takes no attributes.
let
  runTests = import ../lib/run-tests.nix;

  substitutable =
    file: set:
    map (name: "${file}.nix:${name}") (
      builtins.filter (name: (set.${name}.allowSubstitutes or true) != false) (builtins.attrNames set)
    );
in
runTests {
  "every check forbids substitutes but the file writeText writes" = {
    expr = builtins.concatMap (file: substitutable file (import (../ladder + "/${file}.nix"))) (
      import ../lib/fixtures.nix
    );
    expected = [ "run-command.nix:hello" ];
  };
}
