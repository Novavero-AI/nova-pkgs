# ci/channel.nix, the packages of nova-pkgs-unstable.json: what a project adds
# from the set and the public cache serves, each with its version, its
# description and its group, and no rung of the seed ladder.  A package without
# one of them, or of a group there is not, is refused; tests/messages.sh checks
# that the refusal names it.
let
  runTests = import ../lib/run-tests.nix;
  listed = import ../../ci/channel.nix { };

  names = builtins.attrNames listed;
  rungs = builtins.concatLists (builtins.attrValues (import ../../ci/rungs.nix));

  # The list read from a set in which brotli is what change makes of it.
  withBrotli =
    change:
    import ../../ci/channel.nix {
      pkgs = import ../.. {
        overlays = [ (_final: prev: { brotli = change prev.brotli; }) ];
      };
    };
  evaluates = value: (builtins.tryEval (builtins.deepSeq value null)).success;
in
runTests {
  "the packages a project adds are listed" = {
    expr = builtins.filter (name: !(listed ? ${name})) [
      "cmake"
      "curl"
      "gnused"
      "hello"
      "zlib"
    ];
    expected = [ ];
  };

  "every package listed has a version, a description and a group" = {
    expr = builtins.filter (name: !(evaluates listed.${name})) names;
    expected = [ ];
  };

  "no rung of the seed ladder is listed" = {
    expr = builtins.filter (name: builtins.elem name rungs) names;
    expected = [ ];
  };

  "an entry holds what the package says of itself" = {
    expr = listed.curl;
    expected = {
      version = "8.24.0";
      description = "Command line tool for transferring files with URL syntax";
      group = "Libraries";
      homepage = "https://curl.se/";
      mainProgram = "curl";
    };
  };

  "a package with no main program has no mainProgram" = {
    expr = builtins.attrNames listed.zlib;
    expected = [
      "description"
      "group"
      "homepage"
      "version"
    ];
  };

  "a package with no version is refused" = {
    expr = evaluates (withBrotli (brotli: builtins.removeAttrs brotli [ "version" ]));
    expected = false;
  };

  "a package with no description is refused" = {
    expr = evaluates (withBrotli (brotli: brotli // { meta = builtins.removeAttrs brotli.meta [ "description" ]; }));
    expected = false;
  };

  "a package with no group, or of one there is not, is refused" = {
    expr = map (meta: evaluates (withBrotli (brotli: brotli // { meta = meta brotli.meta; }))) [
      (meta: builtins.removeAttrs meta [ "group" ])
      (meta: meta // { group = "Library"; })
    ];
    expected = [ false false ];
  };
}
