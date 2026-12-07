# Reads a workflow's lines for the tests that hold its steps to the files
# beside them: the package set's attributes a job builds, the commands a job
# runs, and the values the workflows spell in more than one place.
let
  text = import ./text.nix;
  inherit (text)
    hasPrefix
    hasSuffix
    hasInfix
    words
    strip
    lines
    drop
    dropWhile
    takeWhile
    firstOccurrences
    textAfter
    ;

  # The workflows' directory, from the repository root.
  workflowsDir = ../../.github/workflows;

  # The workflow whose jobs build the seed ladder, a job for each stage.
  ladderWorkflow = workflowsDir + "/ladder.yml";

  # What precedes the attribute path where a step builds from the package
  # set, which is the repository's default.nix.
  packageSetBuild = "build . -A ";

  # What a step spells where it builds from the package set in any way the
  # reading below does not cover.
  packageSetBuildCommand = "build . ";

  # The lines of a file.
  linesOf = file: lines (builtins.readFile file);

  stripStart =
    line:
    let
      parts = builtins.match "[ \t]*(.*)" line;
    in
    if parts == null then line else builtins.head parts;

  # A line that is only a comment.
  isComment = line: hasPrefix "#" (stripStart line);

  # The lines of a job, without its comments.
  commandsIn = job: builtins.filter (line: !(isComment line)) job;

  # Under `jobs:` a line indented by exactly two spaces is a job's key or a
  # comment.
  isJobKey =
    line:
    let
      next = builtins.substring 2 1 line;
    in
    hasPrefix "  " line && next != "" && next != " " && next != "#";

  # The lines of a job of the workflow, after its key and up to the next job's,
  # or null where the workflow has no such job.
  jobLines =
    jobId: workflow:
    let
      from = dropWhile (line: line != "  ${jobId}:") workflow;
    in
    if from == [ ] then null else takeWhile (line: !(isJobKey line)) (drop 1 from);

  # The loop a line starts, which is `for NAME in WORD ...; do`, as its
  # variable's name and its words, or null.
  forLoop =
    line:
    let
      found = words line;
      items = drop 3 found;
      leading = takeWhile (item: !(hasSuffix ";" item)) items;
      rest = drop (builtins.length leading) items;
      final = builtins.head rest;
    in
    if
      builtins.length found >= 5
      && builtins.elemAt found 0 == "for"
      && builtins.elemAt found 2 == "in"
      && builtins.length rest == 2
      && builtins.elemAt rest 1 == "do"
    then
      {
        name = builtins.elemAt found 1;
        items = leading ++ [ (builtins.substring 0 (builtins.stringLength final - 1) final) ];
      }
    else
      null;

  # The attribute path a step names after `build . -A `: the text up to the
  # first character that neither an attribute path nor a shell variable in
  # one has, without quotes.
  argumentAfter =
    after:
    builtins.replaceStrings [ "\"" ] [ "" ] (
      builtins.head (builtins.match "([A-Za-z0-9._$\"-]*).*" after)
    );

  # The paths an argument names, or null where it is not a path and not the
  # loop's variable in one.
  expand =
    loop: argument:
    let
      variable = "\$${if loop == null then "" else loop.name}";
    in
    if argument == "" then
      null
    else if !(hasInfix "$" argument) then
      [ argument ]
    else if
      loop != null
      && hasInfix variable argument
      && !(hasInfix "$" (builtins.replaceStrings [ variable ] [ "" ] argument))
    then
      map (item: builtins.replaceStrings [ variable ] [ item ] argument) loop.items
    else
      null;

  # One line's builds as `{ builds }`, or as `{ unread }` where the line builds
  # from the package set in a way the reading does not cover.
  buildsOn =
    loop: line:
    let
      after = textAfter packageSetBuild line;
      named = expand loop (argumentAfter after);
    in
    if isComment line then
      { builds = [ ]; }
    else if after != null then
      if named == null then { unread = line; } else { builds = named; }
    else if hasInfix packageSetBuildCommand line then
      { unread = line; }
    else
      { builds = [ ]; };

  # The attribute paths a job's steps build from the package set, in the order
  # the steps first name them, as `{ builds }`, or as `{ error }` where the
  # workflow has no such job or a step builds in a way the reading does not
  # cover.  A step names a path outright or through its loop's variable, alone
  # or inside a path.  A step read wrongly is an error and not a build passed
  # over, so a test fails on a step it cannot read where it would otherwise
  # miss a rung.
  jobPackageSetBuilds =
    jobId: workflow:
    let
      job = jobLines jobId workflow;
      step =
        state: line:
        let
          started = forLoop line;
          loop = if started == null then state.loop else started;
          read = buildsOn loop line;
        in
        {
          inherit loop;
          builds = state.builds ++ (read.builds or [ ]);
          unread = state.unread ++ (if read ? unread then [ read.unread ] else [ ]);
        };
      result = builtins.foldl' step {
        loop = null;
        builds = [ ];
        unread = [ ];
      } job;
    in
    if job == null then
      { error = "the workflow has no job ${jobId}"; }
    else if result.unread != [ ] then
      {
        error = "a step of ${jobId} builds from the package set in a way this test does not read: ${strip (builtins.head result.unread)}";
      }
    else
      { builds = firstOccurrences result.builds; };

  # The value a line gives a key as a literal, `KEY: VALUE` with the value bare
  # or quoted, as a list of that value, or an empty list where the line is not
  # that, the value is empty, or the value is an expression.
  literalValues =
    key: line:
    let
      prefix = "${key}:";
      stripped = stripStart line;
      trimmed = builtins.match "[\"']*(.*[^\"'])?[\"']*" (
        strip (builtins.substring (builtins.stringLength prefix) (-1) stripped)
      );
      value = if trimmed == null || builtins.head trimmed == null then "" else builtins.head trimmed;
    in
    if hasPrefix prefix stripped && value != "" && !(hasPrefix "\${{" value) then [ value ] else [ ];
in
{
  inherit
    workflowsDir
    ladderWorkflow
    linesOf
    commandsIn
    jobLines
    jobPackageSetBuilds
    literalValues
    ;
}
