# The values that workflows spell in more than one place, and that have to
# agree.  The public cache's address and signing key are the CACHE_URL and
# CACHE_PUBLIC_KEY of CI, Seed ladder and Public cache, whose jobs take from
# the cache or publish to it, and a cache move or a key rotation that missed
# one would leave that workflow's jobs asking the old address or trusting the
# old key.  Each value has one spelling, and the workflows known to name it
# are among those found naming it, so a reading that finds nothing fails.
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;
  workflow = import ../lib/workflow.nix;

  cacheWorkflows = [
    "ci.yml"
    "public-cache.yml"
    "seed-ladder.yml"
  ];

  names = text.sorted (
    builtins.filter (name: text.hasSuffix ".yml" name) (builtins.attrNames (builtins.readDir workflow.workflowsDir))
  );

  # Each workflow's lines of code, without its comments.
  code = map (name: {
    inherit name;
    lines = workflow.commandsIn (workflow.linesOf (workflow.workflowsDir + "/${name}"));
  }) names;

  # The workflows that spell the key as a literal, each with the value.
  found =
    key:
    builtins.concatMap (
      file:
      builtins.concatMap (line: map (value: { inherit (file) name; inherit value; }) (workflow.literalValues key line)) file.lines
    ) code;

  # The known workflows that do not name the key, and the values the
  # workflows give it, which are one where it has one spelling.
  oneSpelling =
    known: key:
    let
      spelled = found key;
      values = text.unique (map (spelling: spelling.value) spelled);
    in
    {
      expr = {
        missing = builtins.filter (name: !(builtins.elem name (map (spelling: spelling.name) spelled))) known;
        spellings = values;
      };
      expected = {
        missing = [ ];
        spellings = text.take 1 values;
      };
    };
in
runTests {
  "every workflow names one public cache address, ci.yml, public-cache.yml and seed-ladder.yml among them" =
    oneSpelling cacheWorkflows "CACHE_URL";

  "every workflow names one public cache key, ci.yml, public-cache.yml and seed-ladder.yml among them" =
    oneSpelling cacheWorkflows "CACHE_PUBLIC_KEY";
}
