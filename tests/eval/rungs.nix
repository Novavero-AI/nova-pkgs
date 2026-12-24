# ci/rungs.nix against the CI jobs whose rungs it lists: each stage's list is
# the attributes its job's steps build from the package set, in the order the
# steps first name them, each names a derivation, and the job's STAGE, which
# the steps it shares with the other jobs read, is the stage.  CI realises a stage's
# list before those steps from the public cache in substitute mode, and in the
# next stage's job from the stage's handoff, and fails on a listed rung that
# was built though the cache holds it, so a rung a step builds and the list
# lacks is one those checks never see.
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;
  workflow = import ../lib/workflow.nix;

  pkgs = import ../.. { };
  rungs = import ../../ci/rungs.nix;
  ladder = workflow.linesOf workflow.ladderWorkflow;

  # Each stage of rungs.nix with the job that builds its rungs.
  stageJobs = {
    mes = "mes-windows";
    tinycc = "tinycc-windows";
    gcc46 = "gcc46-windows";
    gcc46-cxx = "gcc46-cxx-windows";
    gcc10 = "gcc10-windows";
    gcc-latest = "gcc-latest-windows";
    x86_64 = "x86_64-windows";
    gcc-x86_64 = "gcc-x86_64-windows";
    native-x86_64 = "native-x86_64-windows";
    bash = "bash-windows";
    stdenv = "stdenv-windows";
  };

  # The rung each stage ends on, so that a workflow read as building nothing
  # does not pass against an empty list.
  knownRungs = {
    mes = "mes.libc";
    tinycc = "seedStdenv.applets";
    gcc46 = "gcc46";
    gcc46-cxx = "gcc46-cxx";
    gcc10 = "mingw-w64-crt-latest";
    gcc-latest = "gcc-latest";
    x86_64 = "mingw-w64-crt-x86_64";
    gcc-x86_64 = "gcc-x86_64";
    native-x86_64 = "gcc-native-x86_64";
    bash = "bash";
    stdenv = "stdenv";
  };

  select =
    path:
    builtins.foldl' (set: name: set.${name}) pkgs (
      builtins.filter builtins.isString (builtins.split "[.]" path)
    );
  isDerivation =
    path:
    let
      value = select path;
    in
    builtins.isAttrs value && (value.type or null) == "derivation";

  # What the job builds, or its error, which is the result a test compares so
  # that a step the reading cannot cover shows its line.
  builtBy =
    jobId:
    let
      read = workflow.jobPackageSetBuilds jobId ladder;
    in
    read.builds or read.error;

  # The lines of a job that set STAGE, for the job or for a step.
  stageLines =
    jobId:
    let
      job = workflow.jobLines jobId ladder;
    in
    builtins.filter (text.hasInfix "STAGE:") (if job == null then [ ] else workflow.commandsIn job);
in
runTests (
  {
    "rungs.nix lists the ladder's stages" = {
      expr = builtins.attrNames rungs;
      expected = text.sorted (builtins.attrNames stageJobs);
    };

    "every rung is a derivation of the package set" = {
      expr = builtins.filter (path: !(isDerivation path)) (
        text.firstOccurrences (builtins.concatLists (builtins.attrValues rungs))
      );
      expected = [ ];
    };

    "each stage's job sets STAGE to the stage, and no step of it sets another" = {
      expr = builtins.mapAttrs (_stage: stageLines) stageJobs;
      expected = builtins.mapAttrs (stage: _jobId: [ "      STAGE: ${stage}" ]) stageJobs;
    };

    "each stage's list reaches its last rung" = {
      expr = builtins.filter (stage: !(builtins.elem knownRungs.${stage} rungs.${stage})) (
        builtins.attrNames knownRungs
      );
      expected = [ ];
    };
  }
  // builtins.listToAttrs (
    map (stage: {
      name = "the ${stage} stage's rungs are what ${stageJobs.${stage}} builds from the package set, in order";
      value = {
        expr = builtBy stageJobs.${stage};
        expected = rungs.${stage};
      };
    }) (builtins.attrNames stageJobs)
  )
)
