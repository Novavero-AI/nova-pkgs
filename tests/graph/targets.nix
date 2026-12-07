# The derivations the graph tests read, as a set of them for
# `derivation show --recursive` to print the graph of.  The command finds the
# derivations in a set, and in the sets within it that say
# recurseForDerivations.  It does not look inside a derivation: those a
# derivation holds as attributes (a package's src) are in the graph through
# the derivations that need them.
#
# A test names a target by its attribute path in this set
# (tests/lib/graph.nix):
#
#   pkgs.<attribute path>   the package set's derivations, to the depth the
#                           set nests its own (pkgs.tinycc.boot-mes.compiler)
#   <fixture>.<attribute>   the derivations of tests/ladder/<fixture>.nix
#   sources.source<n>       the nth derivation of ci/sources.nix
let
  pkgs = import ../.. { };

  # How far below the set a package's derivations are found: the set's own
  # nesting is three deep (tinycc.boot-mes.compiler).
  packageDepth = 3;

  # The checks the ladder's jobs build: tests/ladder/<name>.nix, each a set
  # of derivations.
  fixtureNames = import ../lib/fixtures.nix;

  isDerivation = value: builtins.isAttrs value && (value.type or null) == "derivation";

  # The value where it is a derivation, and otherwise a set of the
  # derivations at most depth sets below it, which says to search itself, or
  # null where it has none, so that the sets that hold no derivation are
  # left out.
  derivationsIn =
    depth: value:
    if isDerivation value then
      value
    else if depth > 0 && builtins.isAttrs value then
      let
        found = builtins.filter (entry: entry.value != null) (
          map (name: {
            inherit name;
            value = derivationsIn (depth - 1) value.${name};
          }) (builtins.attrNames value)
        );
      in
      if found == [ ] then null else builtins.listToAttrs found // { recurseForDerivations = true; }
    else
      null;

  # The derivations of a list as a set, each named by its place in the list,
  # since the search does not enter a list that a set holds.
  indexed =
    list:
    builtins.listToAttrs (
      builtins.genList (index: {
        name = "source${toString index}";
        value = builtins.elemAt list index;
      }) (builtins.length list)
    )
    // {
      recurseForDerivations = true;
    };

  fixtures = builtins.listToAttrs (
    map (name: {
      inherit name;
      value = derivationsIn 1 (import (../ladder + "/${name}.nix"));
    }) fixtureNames
  );
in
fixtures
// {
  pkgs = derivationsIn packageDepth pkgs;
  sources = indexed (import ../../ci/sources.nix);
}
