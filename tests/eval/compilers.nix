# ci/compilers.nix, the compilers of nova-pkgs-unstable.json: each with the
# version its derivation's name ends in, and one that names none refused.
let
  runTests = import ../lib/run-tests.nix;
  pkgs = import ../.. { };
  compilers = import ../../ci/compilers.nix;

  # The versions read from a set whose C compiler has this name.
  withCc =
    name:
    compilers {
      pkgs = pkgs // {
        stdenv = pkgs.stdenv // {
          cc = { inherit name; };
        };
      };
    };
in
runTests {
  "every compiler has a version of numbers and dots" = {
    expr = builtins.filter (version: builtins.match "[0-9]+(\\.[0-9]+)+" version == null) (
      builtins.attrValues (compilers { })
    );
    expected = [ ];
  };

  "the compilers are those a recipe does not name" = {
    expr = builtins.attrNames (compilers { });
    expected = [
      "gcc"
      "rustc"
    ];
  };

  "a compiler's version is the one its name ends in" = {
    expr = (withCc "gcc-native-x86_64-17.1.0").gcc;
    expected = "17.1.0";
  };

  "a compiler whose name has no version is refused" = {
    expr = (builtins.tryEval (withCc "gcc").gcc).success;
    expected = false;
  };
}
