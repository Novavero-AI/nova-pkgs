# How ../lib/workflow.nix reads a workflow in which a job names a step another
# job writes out under an anchor: the step's lines stand in the alias's place,
# so a test sees what the job runs, and an alias it cannot put a step in place
# of is an error and not a line passed over.
let
  runTests = import ../lib/run-tests.nix;
  workflow = import ../lib/workflow.nix;

  steps = [
    "jobs:"
    "  first:"
    "    steps:"
    "      # Builds a."
    "      - &build-a"
    "        name: Build a"
    "      # A comment within the step."
    "        run: |"
    "          echo a"
    ""
    "          nova-nix build . -A a"
    ""
    "      # Builds b."
    "      - name: Build b"
    "        run: nova-nix build . -A b"
    "  second:"
    "    steps:"
    "      - name: Build c"
    "        run: nova-nix build . -A c"
  ];

  # What a job builds, with lines added to the second.
  builds = jobId: added: workflow.jobPackageSetBuilds jobId (workflow.withoutAliases (steps ++ added));

  # The cases, by name, whose lines are read in the second job without an
  # error.
  accepted =
    cases:
    builtins.filter (
      name: (builtins.tryEval (builtins.deepSeq (builds "second" cases.${name}) null)).success
    ) (builtins.attrNames cases);
in
runTests {
  "an anchored step is read where it is written, up to the next step" = {
    expr = builds "first" [ ];
    expected.builds = [
      "a"
      "b"
    ];
  };

  "its alias is read as the step, in its place" = {
    expr = builds "second" [
      "      - *build-a"
      "      - run: nova-nix build . -A d"
    ];
    expected.builds = [
      "c"
      "a"
      "d"
    ];
  };

  "so is one with more spaces, and one with a comment" = {
    expr = map (alias: builds "second" [ alias ]) [
      "      -   *build-a"
      "      - *build-a # As the first job does."
    ];
    expected = [
      {
        builds = [
          "c"
          "a"
        ];
      }
      {
        builds = [
          "c"
          "a"
        ];
      }
    ];
  };

  "every other alias is refused" = {
    expr = accepted {
      "a name with no anchor" = [ "      - *build-e" ];
      "a step's value" = [ "      - run: *build-a" ];
      "a value below its key" = [
        "      - env:"
        "          *build-a"
        "        run: echo"
      ];
      "a step on the line below its dash" = [
        "      -"
        "        *build-a"
      ];
      "a step in braces" = [ "      - { run: *build-a }" ];
      "a merge key" = [ "      - <<: *build-a" ];
      "after a script" = [
        "      - run: |"
        "          echo"
        "        env: *build-a"
      ];
      "a value of an anchored step" = [
        "      - &build-f"
        "        env: *build-a"
        "      - *build-f"
      ];
    };
    expected = [ ];
  };

  "a name with two anchors is refused, on a step and on a value" = {
    expr = accepted {
      "a step" = [
        "      - &build-a"
        "        run: nova-nix build . -A e"
        "      - *build-a"
      ];
      "a value" = [
        "      - run: &build-a nova-nix build . -A e"
        "      - *build-a"
      ];
    };
    expected = [ ];
  };

  "a script's own asterisks and ampersands are no aliases and no anchors" = {
    expr = builds "second" [
      "      - run: |"
      "          case $got in"
      "            *build-a*) nova-nix build . -A d &build-a ;;"
      "          esac"
      "          rm -- *.log"
      "      - *build-a"
    ];
    expected.builds = [
      "c"
      "d"
      "a"
    ];
  };
}
