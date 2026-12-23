# nuStdenv's phases as a list: the names a package lists are the ones it runs,
# in order; a package that gives no list has nixpkgs', with the phases its
# tools provide; replacePhase, removePhase and insertAfter change the phase they
# name, and refuse a name the list does not hold; an attribute named after a phase changes it, given at first
# or by overrideAttrs; and a package that lists something that is not a phase is
# refused.
let
  runTests = import ../lib/run-tests.nix;
  pkgs = import ../.. { };
  inherit (pkgs) nuStdenv;

  phases = [
    nuStdenv.phases.unpack
    (nuStdenv.phase "build" "print build")
    (nuStdenv.phase "install" "print install")
  ];
  extra = nuStdenv.phase "extra" "print extra";
  namesOf =
    list:
    (nuStdenv.mkDerivation {
      name = "phases";
      phases = list;
    }).phaseNames;
  refused = value: !(builtins.tryEval (builtins.deepSeq value value)).success;

  attributes = {
    unpackPhase.sourceRoot = "foo";
    cmakeBuildPhase = "print changed";
  };
  withAttributes =
    more:
    nuStdenv.mkDerivation (
      {
        name = "attributes";
        phases = [
          nuStdenv.phases.unpack
          (nuStdenv.phase "cmake-build" "print build")
        ];
      }
      // attributes
      // more
    );
  hasInfix = (import ../lib/text.nix).hasInfix;
in
runTests {
  testOrder = {
    expr = namesOf phases;
    expected = [ "unpack" "build" "install" ];
  };
  testReplace = {
    expr = namesOf (nuStdenv.lib.replacePhase "build" extra phases);
    expected = [ "unpack" "extra" "install" ];
  };
  testRemove = {
    expr = namesOf (nuStdenv.lib.removePhase "build" phases);
    expected = [ "unpack" "install" ];
  };
  testInsertAfter = {
    expr = namesOf (nuStdenv.lib.insertAfter "build" extra phases);
    expected = [ "unpack" "build" "extra" "install" ];
  };
  # Every package's list, which an input that provides phases does not change, and
  # which has the phases that are on.
  testStandard = {
    expr = map (package: package.phaseNames) [
      (nuStdenv.mkDerivation { name = "standard"; })
      (nuStdenv.mkDerivation {
        name = "cmake";
        nativeBuildInputs = [ pkgs.cmake ];
        doCheck = true;
        dontPatch = true;
        preBuildPhases = [ extra ];
      })
    ];
    expected = [
      [ "unpack" "patch" "configure" "build" "install" "fixup" ]
      [ "unpack" "configure" "extra" "build" "check" "install" "fixup" ]
    ];
  };
  testProvided = {
    expr =
      let
        driver = args: (nuStdenv.mkDerivation ({ name = "provided"; nativeBuildInputs = [ pkgs.cmake ]; } // args)).driver;
      in
      [
        (hasInfix "cmake-configure phase --flags $configureFlags" (driver { }))
        (hasInfix "cmake-build phase" (driver { }))
        (hasInfix "cmake" (driver { dontUsePhasesOf = [ pkgs.cmake ]; }))
        (hasInfix "make-build phase" (driver { dontUsePhasesOf = [ pkgs.cmake ]; }))
      ];
    expected = [ true true false true ];
  };
  testUnknownNames = {
    expr = map refused [
      (namesOf (nuStdenv.lib.replacePhase "biuld" extra phases))
      (namesOf (nuStdenv.lib.removePhase "biuld" phases))
      (namesOf (nuStdenv.lib.insertAfter "biuld" extra phases))
    ];
    expected = [ true true true ];
  };
  testNotAPhase = {
    expr = refused (namesOf [ "build" ]);
    expected = true;
  };
  # Attributes given by overrideAttrs make the package that has them at first.
  testOverrideAttrs = {
    expr = map (change: ((withAttributes { cmakeBuildPhase = "print other"; }).overrideAttrs change).drvPath) [
      attributes
      (_old: attributes)
    ];
    expected = [
      (withAttributes { }).drvPath
      (withAttributes { }).drvPath
    ];
  };
  testAttributeKeepsAfter = {
    expr = hasInfix "\"after\": [r#'unpack'#]" (nuStdenv.mkDerivation {
      name = "after";
      phases = [
        nuStdenv.phases.unpack
        (nuStdenv.mkPhase {
          name = "late";
          module = ../../pkgs/stdenv/nu/phases/unpack.nu;
          after = [ "unpack" ];
        })
      ];
      latePhase = "print late";
    }).driver;
    expected = true;
  };
  # The files of a package's own code are named after the Nix file and the
  # attribute it is written in, so an error in one says where that is, and the position
  # of each says whether the line there is the code's own.
  testPhaseFiles = {
    expr = [
      (withAttributes { }).phaseFiles
      (builtins.mapAttrs (_: p: p.generated) (withAttributes { }).phasePositions)
    ];
    expected = [
      {
        ".phases/tests/eval/nu-stdenv.nix - cmakeBuildPhase.nu" = "print changed\n";
        ".phases/tests/eval/nu-stdenv.nix - unpackPhase.nu" = "unpack phase --source-root (r#'foo'#)\n";
      }
      {
        ".phases/tests/eval/nu-stdenv.nix - cmakeBuildPhase.nu" = false;
        ".phases/tests/eval/nu-stdenv.nix - unpackPhase.nu" = true;
      }
    ];
  };
  # Where in the file is no part of the derivation: an edit above a phase
  # rebuilds nothing.
  testLinesNotInDerivation = {
    expr =
      (nuStdenv.mkDerivation {
        name = "lines";
        phases = [ extra ];
      }).drvPath;
    expected =
      (nuStdenv.mkDerivation {
        name = "lines";

        phases = [ extra ];
      }).drvPath;
  };
}
