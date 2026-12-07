# The seed stdenv installs in parallel where a package builds in parallel,
# and does not turn installing off for a package that says nothing: a
# derivation that sets enableParallelBuilding gets enableParallelInstalling
# set with it, unless the package sets that itself.
let
  runTests = import ../lib/run-tests.nix;
  mk = (import ../.. { }).seedStdenv.mkDerivation;

  installing =
    drv:
    if drv.drvAttrs ? enableParallelInstalling then
      if drv.drvAttrs.enableParallelInstalling then "on" else "off"
    else
      "unset";
in
runTests {
  "the seed stdenv installs in parallel where a package builds in parallel and does not turn installing off" = {
    expr = map installing [
      (mk {
        name = "a";
        enableParallelBuilding = true;
      })
      (mk {
        name = "b";
        enableParallelBuilding = true;
        enableParallelInstalling = false;
      })
      (mk { name = "c"; })
    ];
    expected = [
      "on"
      "off"
      "unset"
    ];
  };
}
