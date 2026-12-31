# The module system of NixOS, as nixpkgs' lib has it, for a configuration that is
# made of modules:
#
#   (evalModules { modules = [ ./configuration.nix ]; }).config
#
# This is the `lib` each module is given: the functions of ./modules.nix,
# ./options.nix and ./types.nix, and the ones of ./module-helpers.nix, which those
# call.  They come from nixpkgs, and name one another by the parts of its lib.
let
  helpers = import ./module-helpers.nix { inherit lib; };
  modules = import ./modules.nix { inherit lib; };
  options = import ./options.nix { inherit lib; };
  types = import ./types.nix { inherit lib; };

  lib =
    helpers
    // options
    // {
      inherit modules options types;
      trivial = helpers;
      lists = helpers;
      attrsets = helpers;
      strings = helpers;
      generators = helpers;

      # types.path asks for no place in the store, and the functions of nixpkgs for
      # paths are not here for the types that do.
      hasStorePathPrefix =
        _: throw "types.pathWith takes no inStore in this copy of the module system of nixpkgs";

      inherit (builtins)
        attrNames
        deepSeq
        concatLists
        concatStringsSep
        elem
        elemAt
        filter
        genList
        head
        isAttrs
        isBool
        isInt
        isList
        isPath
        isString
        length
        listToAttrs
        match
        replaceStrings
        stringLength
        substring
        tail
        toJSON
        toString
        ;
      inherit (modules)
        evalModules
        mergeDefinitions
        mergeOptionDecls
        mkAfter
        mkBefore
        mkDefault
        mkForce
        mkIf
        mkMerge
        mkOptionDefault
        mkOrder
        mkOverride
        ;
      inherit (types) isType;
    };
in
lib
