# What lib.makeMkDerivation gives a package of any stdenv.  Its derivation
# installs in parallel where it builds in parallel, and does not have
# installing turned off where it says nothing: enableParallelBuilding brings
# enableParallelInstalling with it, unless the package sets that itself.  Its
# srcs, which ci/sources.nix collects, are the archive it fetches.
let
  runTests = import ../lib/run-tests.nix;

  # A mkDerivation whose derivation is the attributes it is given.
  mk = (import ../../lib).makeMkDerivation (attrs: {
    drvAttrs = attrs;
  });

  installing =
    drv:
    if drv.drvAttrs ? enableParallelInstalling then
      if drv.drvAttrs.enableParallelInstalling then "on" else "off"
    else
      "unset";

  # outputHash marks a src as a fetch.
  archive = {
    outputHash = "";
  };
in
runTests {
  "a package installs in parallel where it builds in parallel and does not have installing turned off" = {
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

  "srcs holds a src that is fetched, and neither a path nor a src the package lacks" = {
    expr = map (drv: drv.srcs) [
      (mk {
        name = "a";
        src = archive;
      })
      (mk {
        name = "b";
        src = ./.;
      })
      (mk { name = "c"; })
    ];
    expected = [
      [ archive ]
      [ ]
      [ ]
    ];
  };
}
