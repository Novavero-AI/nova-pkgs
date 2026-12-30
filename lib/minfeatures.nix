# The features of the evaluator the package set needs, each a description and
# a condition that holds when the evaluator has it.  These are the builtins
# the set calls that an evaluator may lack; the others are as old as the
# language.  An evaluator's version cannot say what it has, since nova-nix
# answers builtins.nixVersion with the upstream version it matches whatever
# its own, so each builtin is looked for by name.
#
#   all        every feature
#   supported  the ones the evaluator has
#   missing    the ones it lacks
let
  builtin = name: {
    description = "builtins.${name}";
    condition = builtins ? ${name};
  };

  all = map builtin [
    "concatMap"
    "fetchGit"
    "fromJSON"
    "fromTOML"
    "functionArgs"
    "groupBy"
    "intersectAttrs"
    "mapAttrs"
    "match"
    "parseDrvName"
    "placeholder"
    "readDir"
    "split"
    "storeDir"
  ];
in
{
  inherit all;
  supported = builtins.filter (feature: feature.condition) all;
  missing = builtins.filter (feature: !feature.condition) all;
}
