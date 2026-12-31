# The module system of ../../lib/module-system.nix: how the definitions of an
# option are merged, what each type takes, and what is refused.
let
  runTests = import ../lib/run-tests.nix;
  lib = import ../../lib/module-system.nix;
  inherit (lib) mkOption types;

  configOf = modules: (lib.evalModules { inherit modules; }).config;

  # The value of one option of a type, given its definitions.
  merged =
    type: definitions:
    (configOf ([ { options.it = mkOption { inherit type; }; } ] ++ map (it: { inherit it; }) definitions)).it;

  # Whether a value is there all the way down.
  works = value: (builtins.tryEval (builtins.deepSeq value true)).success;
  takes = type: value: works (merged type [ value ]);
in
runTests {
  "a definition replaces the default" = {
    expr =
      (configOf [
        { options.port = mkOption { type = types.port; default = 80; }; }
        { port = 81; }
      ]).port;
    expected = 81;
  };

  "mkForce goes before a plain definition, and that before mkDefault" = {
    expr = [
      (merged types.int [ 1 (lib.mkForce 2) (lib.mkDefault 3) ])
      (merged types.int [ 1 (lib.mkDefault 3) ])
    ];
    expected = [ 2 1 ];
  };

  "mkIf leaves out what it marks, one option or many" = {
    expr = configOf [
      { options.a = mkOption { type = types.int; default = 0; }; options.b = mkOption { type = types.int; default = 0; }; }
      (lib.mkIf false { a = 1; })
      { config = lib.mkIf true { b = 2; }; }
    ];
    expected = { a = 0; b = 2; };
  };

  "lists are joined, and mkBefore and mkAfter order them" = {
    expr = merged (types.listOf types.int) [ (lib.mkAfter [ 3 ]) [ 2 ] (lib.mkBefore [ 1 ]) ];
    expected = [ 1 2 3 ];
  };

  "mkMerge is each of its parts" = {
    expr = merged (types.attrsOf types.int) [ (lib.mkMerge [ { a = 1; } (lib.mkIf false { b = 2; }) { c = 3; } ]) ];
    expected = { a = 1; c = 3; };
  };

  "lines are joined by line ends, those of the last module first" = {
    expr = merged types.lines [ "one" "two" ];
    expected = "two\none";
  };

  "a module reads what another one sets, through imports" = {
    expr =
      (configOf [
        {
          imports = [
            ({ config, lib, ... }: {
              options.on = lib.mkEnableOption "it";
              options.said = lib.mkOption { type = lib.types.str; default = "off"; };
              config = lib.mkIf config.on { said = "on"; };
            })
          ];
          on = true;
        }
      ]).said;
    expected = "on";
  };

  "a submodule has its name, its defaults, and what several definitions set" = {
    expr =
      merged
        (types.attrsOf (types.submodule ({ name, ... }: {
          options.called = mkOption { type = types.str; default = name; };
          options.size = mkOption { type = types.int; };
        })))
        [ { a.size = 1; } { b = { size = 2; called = "c"; }; } ];
    expected = {
      a = { called = "a"; size = 1; };
      b = { called = "c"; size = 2; };
    };
  };

  "attrTag takes one of its tags" =
    let
      type = types.attrTag {
        tcp = mkOption { type = types.port; };
        pipe = mkOption { type = types.str; };
      };
    in
    {
      expr = [ (merged type [ { tcp = 80; } ]) (takes type { tcp = "x"; }) (takes type { other = 1; }) (takes type { tcp = 1; pipe = "p"; }) ];
      expected = [ { tcp = 80; } false false false ];
    };

  "each type takes its own values" = {
    expr = [
      (takes types.str "a")
      (takes types.bool true)
      (takes types.int (-1))
      (takes (types.ints.between 1 3) 3)
      (takes types.ints.unsigned 0)
      (takes types.port 65535)
      (takes (types.enum [ "a" "b" ]) "b")
      (takes (types.nullOr types.str) null)
      (takes (types.strMatching "[0-9]+") "12")
      (takes (types.oneOf [ types.bool types.int types.str ]) 1)
      (takes (types.nonEmptyListOf types.str) [ "a" ])
      (merged types.anything [ { a = 1; } { b.c = [ 2 ]; } ])
    ];
    expected = builtins.genList (_: true) 11 ++ [ { a = 1; b.c = [ 2 ]; } ];
  };

  "and refuses others" = {
    expr = builtins.filter (case: takes case.type case.value) [
      { type = types.str; value = 1; }
      { type = types.bool; value = "true"; }
      { type = types.int; value = "1"; }
      { type = types.ints.between 1 3; value = 4; }
      { type = types.ints.unsigned; value = -1; }
      { type = types.port; value = 65536; }
      { type = types.enum [ "a" "b" ]; value = "c"; }
      { type = types.nullOr types.str; value = 1; }
      { type = types.strMatching "[0-9]+"; value = "12a"; }
      { type = types.nonEmptyListOf types.str; value = [ ]; }
      { type = types.listOf types.str; value = [ 1 ]; }
      { type = types.attrsOf types.int; value = { a = "b"; }; }
      { type = types.package; value = "none"; }
    ];
    expected = [ ];
  };

  "what no option declares, two values for one thing, and no value are refused" = {
    expr = map works [
      (configOf [ { options.a = mkOption { type = types.int; default = 1; }; } { b = 1; } ])
      (merged types.int [ 1 2 ])
      (merged types.int [ ])
    ];
    expected = [ false false false ];
  };
}
