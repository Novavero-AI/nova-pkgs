# The arguments the stdenv gives bash, as nixpkgs' mkDerivation gives them:
# -e, source-stdenv.sh, which sources the stdenv's setup, and then the
# package's own builder script or default-builder.sh, which runs
# genericBuild; and a package's own args instead, unchanged.  Without
# source-stdenv.sh nothing sources the setup, and genericBuild is no command.
let
  runTests = import ../lib/run-tests.nix;
  mk = (import ../.. { }).stdenv.mkDerivation;

  argumentNames = drv: map baseNameOf drv.drvAttrs.args;
in
runTests {
  "a package with no builder or args runs default-builder.sh after source-stdenv.sh" = {
    expr = argumentNames (mk { name = "a"; });
    expected = [
      "-e"
      "source-stdenv.sh"
      "default-builder.sh"
    ];
  };

  "a package's own builder script follows source-stdenv.sh" = {
    expr = argumentNames (mk {
      name = "b";
      builder = ./stdenv-args.nix;
    });
    expected = [
      "-e"
      "source-stdenv.sh"
      "stdenv-args.nix"
    ];
  };

  "a package's own args replace the stdenv's" = {
    expr = argumentNames (mk {
      name = "c";
      args = [
        "-c"
        "true"
      ];
    });
    expected = [
      "-c"
      "true"
    ];
  };
}
