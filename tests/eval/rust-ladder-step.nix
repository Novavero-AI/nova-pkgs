# ladder.yml's Stdenv job against the Rust program it builds, so that a change
# to a rung under the native toolchain is shown to still link Rust, where the
# toolchain is built.  The job builds tests/ladder/rust.nix's checks after it
# hands its store to the Bash stage, so that stage's handoff does not carry
# the Rust toolchain, and before the check of its audit of the processes it
# started, which then covers the build; it compares what the program prints
# with rust-checks-answer.txt; and it holds the program to naming neither the
# store directory nor its build directory, as it holds GNU Hello.
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;
  workflow = import ../lib/workflow.nix;

  stdenvJob = "stdenv-windows";
  answerFile = "tests/ladder/rust-checks-answer.txt";

  # The lines that bound the build, and the build and the check of the names
  # in its program, in the order they run.
  steps = [
    "--compression zstd --all"
    "build tests/ladder/rust.nix -A checks"
    "no-build-path.sh checks"
    "process-audit.sh check"
  ];

  job = workflow.jobLines stdenvJob (workflow.linesOf workflow.ladderWorkflow);
  commands = if job == null then throw "the workflow has no job ${stdenvJob}" else workflow.commandsIn job;

  # The index of the first line that has the needle, or null.
  position =
    needle:
    let
      found = builtins.filter (index: text.hasInfix needle (builtins.elemAt commands index)) (
        builtins.genList (index: index) (builtins.length commands)
      );
    in
    if found == [ ] then null else builtins.head found;
  positions = map position steps;
  inOrder = positions: builtins.all (index: builtins.elemAt positions index < builtins.elemAt positions (index + 1)) (
    builtins.genList (index: index) (builtins.length positions - 1)
  );
in
runTests {
  "the Stdenv job builds the Rust checks, and checks that the program names no store or build directory, between its push to the Bash stage's handoff and its audit's check" = {
    expr = {
      missing = builtins.filter (needle: position needle == null) steps;
      inOrder = !(builtins.elem null positions) && inOrder positions;
    };
    expected = {
      missing = [ ];
      inOrder = true;
    };
  };

  "it compares what the program prints with rust-checks-answer.txt" = {
    expr = builtins.any (text.hasInfix answerFile) commands;
    expected = true;
  };
}
