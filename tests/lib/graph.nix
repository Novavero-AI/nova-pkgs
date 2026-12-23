# The derivation graph of the package set's targets, read from the JSON that
# `nova-nix derivation show --recursive` prints for tests/graph/targets.nix
# (tests/graph/dump.sh writes it), and the questions the graph tests ask of
# it.
#
# A test names a target by its attribute path in tests/graph/targets.nix, the
# set the dump is made of.  The path evaluates to the derivation, and the file
# name of its drvPath is the derivation's key in the dump.
#
# The dump has the format of upstream Nix's `nix derivation show`: a
# derivation is named by its file name, the derivations and sources it needs
# are named by file name too, and the paths in its args and env are whole
# store paths.  It tells a source that evaluation wrote from text apart from
# one it copied from a file only by name, so a test that holds a source to
# be written from known text compares its path with the path the text
# makes (textSource), and any other test compares the names of the copied
# sources (copiedSources) with the ones it expects.
{ dump }:
let
  text = import ./text.nix;
  inherit (text)
    sorted
    setOf
    hasPrefix
    unique
    words
    lines
    strip
    ;

  document = builtins.fromJSON (builtins.readFile dump);
  derivations = document.derivations;

  # The store directory the dump spells its paths with.
  storeDir = "/nix/store";

  # The characters of a store path's file name that are its hash and the
  # dash after it.
  hashLength = 33;

  targets = import ../graph/targets.nix;

  isDerivation = value: builtins.isAttrs value && (value.type or null) == "derivation";

  # The file name of a derivation, which is its key in the dump.
  fileOfDerivation =
    drv:
    let
      file = builtins.baseNameOf (builtins.unsafeDiscardStringContext drv.drvPath);
    in
    if derivations ? ${file} then
      file
    else
      throw "graph: ${drv.name} (${file}) is not in ${toString dump}";

  # The target a key names, by its attribute path in targets.nix.  A path
  # goes on into a derivation's own attributes, as pkgs.mes.nyacc.src does.
  targetOf =
    key:
    builtins.foldl' (
      found: name:
      if builtins.isAttrs found && found ? ${name} then found.${name} else throw "graph: no target ${key}"
    ) targets (builtins.filter builtins.isString (builtins.split "\\." key));

  # The derivation file name of a target, by its attribute path.
  fileOf = key: fileOfDerivation (targetOf key);

  # The file names of the derivations the files name need, themselves
  # included.
  closureOfFiles =
    files:
    map (item: item.key) (builtins.genericClosure {
      startSet = map (file: { key = file; }) files;
      operator =
        item: map (file: { key = file; }) (builtins.attrNames derivations.${item.key}.inputs.drvs);
    });

  # The file names of the derivations the targets need, themselves included.
  closure = keys: closureOfFiles (map fileOf keys);

  # A fetch is a derivation of one of the builtin fetchers, or one that runs a
  # downloader, as fetchCargoCrates runs cargo, and so is let see the proxies.
  isFetch =
    drv:
    drv.builder == "builtin:fetchurl" || drv.builder == "builtin:fetchzip" || drv.env ? impureEnvVars;
  isFixedOutput = drv: drv.outputs.out ? hash;
  isLeaf = drv: drv.inputs.drvs == { };

  # The name of an input source, without the hash that begins its file name.
  sourceName = file: builtins.substring hashLength (builtins.stringLength file) file;

  # The text files the package set's recipes write with builtins.toFile,
  # which the dump shows as sources like the files copied from this
  # repository.  A source of one of these names is taken to be the text.
  textFileNames = [
    "BB_VER.h"
    "advapi32.def"
    "bash-patches.sh"
    "busybox-w32-applets.sh"
    "busybox-w32-edits.sha256"
    "common_bufsiz.h"
    "config.h"
    "config_tccdefs.h"
    "embedded_scripts.h"
    "gcc46.sh"
    "kaem-bin.kaem"
    "kernel32.def"
    "libgcc-eh.sh"
    "mescc-tools-bin.kaem"
    "mescc-tools-extra-bin.kaem"
    "write-text.kaem"
  ];
in
rec {
  inherit (text)
    sorted
    normalised
    hasPrefix
    hasSuffix
    hasInfix
    take
    drop
    dropWhile
    unique
    words
    strip
    lines
    commandsOf
    cStrings
    ;

  inherit
    derivations
    storeDir
    isFetch
    isFixedOutput
    isLeaf
    sourceName
    textFileNames
    fileOf
    fileOfDerivation
    closure
    closureOfFiles
    ;

  # --- Targets and what they need --------------------------------------

  # The derivation of a target, and its output path.
  derivationOf = key: derivations.${fileOf key};
  outputOf = key: (derivationOf key).env.out;

  # The keys of the derivations targets.nix holds in its searched sets.
  targetKeys =
    let
      keysIn =
        prefix: set:
        builtins.concatMap (
          name:
          let
            value = set.${name};
            key = if prefix == "" then name else "${prefix}.${name}";
          in
          if isDerivation value then
            [ key ]
          else if builtins.isAttrs value then
            keysIn key value
          else
            [ ]
        ) (builtins.attrNames set);
    in
    keysIn "" targets;

  # The derivations the targets need, themselves included.
  needed = keys: map (file: derivations.${file}) (closure keys);

  # The derivations the targets need that the before targets do not, which
  # is what a rung of the ladder adds to the rungs under it.
  addedBy =
    before: keys:
    let
      held = setOf (closure before);
    in
    map (file: derivations.${file}) (builtins.filter (file: !(held ? ${file})) (closure keys));

  # --- Derivations -----------------------------------------------------

  inputsOf = drv: map (file: derivations.${file}) (builtins.attrNames drv.inputs.drvs);
  namesOf = list: sorted (map (drv: drv.name) list);

  # The names of the derivations in a list that are not fetches and are not
  # of the platform.
  offPlatform =
    platform: list:
    namesOf (builtins.filter (drv: !(isFetch drv) && drv.system != platform) list);

  # The derivations in a list that need no derivation, by name, and whether
  # each is a fetch with a fixed output.
  leavesOf =
    list:
    let
      found = builtins.filter isLeaf list;
    in
    {
      names = namesOf found;
      allFixedFetches = builtins.all (drv: isFetch drv && isFixedOutput drv) found;
    };

  # --- Input sources ---------------------------------------------------

  # The path the store gives a text that evaluation writes with
  # builtins.toFile, which is the path of the source a derivation reads it
  # from, without the store directory.
  textSource =
    name: text: builtins.baseNameOf (builtins.unsafeDiscardStringContext (builtins.toFile name text));

  # The input sources of a derivation that have the name, as a flag or a
  # variable spells their store paths.
  sourcesNamed =
    name: drv:
    map (file: "${storeDir}/${file}") (
      builtins.filter (file: sourceName file == name) drv.inputs.srcs
    );

  # The names of the input sources of a list of derivations that are none
  # of the texts the recipes write: the files and directories of this
  # repository the derivations read, once for each derivation that reads
  # one.
  copiedSources =
    list:
    sorted (
      builtins.filter (name: !(builtins.elem name textFileNames)) (
        map sourceName (builtins.concatMap (drv: drv.inputs.srcs) list)
      )
    );

  # The same, once for each file or directory however many derivations read
  # it.
  copiedSourcesOnce =
    list:
    sorted (
      map sourceName (
        builtins.filter (file: !(builtins.elem (sourceName file) textFileNames)) (
          unique (builtins.concatMap (drv: drv.inputs.srcs) list)
        )
      )
    );

  # The script writeText and every runCommand of stage0-pe32 copy their text
  # with, which is the one text the tests know whole.
  writeTextScript = "cp \${textPath} \${out}\n";
  knownTexts."write-text.kaem" = textSource "write-text.kaem" writeTextScript;

  # The names of the input sources of a list of derivations that are the
  # texts the recipes write, each once, a source with the name of a text
  # the tests know whole marked where its path is not the one that text
  # makes.
  writtenSources =
    list:
    unique (
      map (
        file:
        if knownTexts ? ${sourceName file} && knownTexts.${sourceName file} != file then
          "${sourceName file} (other text)"
        else
          sourceName file
      ) (
        builtins.filter (file: builtins.elem (sourceName file) textFileNames) (
          builtins.concatMap (drv: drv.inputs.srcs) list
        )
      )
    );

  # --- Scripts ---------------------------------------------------------

  # The script a kaem.runCommand runs, which writeText writes as the
  # derivation <name>-builder and passes as its text variable, or null for a
  # derivation that has none.
  scriptOf =
    drv:
    let
      found = builtins.filter (input: input.name == "${drv.name}-builder") (inputsOf drv);
    in
    if found == [ ] then null else (builtins.head found).env.text or "";

  # The script a kaem.runCommand runs, found by its last argument, which is
  # the path of the derivation that writes it, or null for a derivation
  # whose last argument is none.
  scriptOfArgument =
    drv:
    let
      inputs = inputsOf drv;
      last = if drv.args == [ ] then null else builtins.elemAt drv.args (builtins.length drv.args - 1);
      found = builtins.filter (input: input.env.out == last) inputs;
    in
    if found == [ ] then null else (builtins.head found).env.text or "";

  # The scripts of the derivations of a list that have one, found by their
  # last argument.
  scriptsOfArgument = list: builtins.filter (script: script != null) (map scriptOfArgument list);

  # The scripts of the derivations of a list that have one.
  scriptsOf = list: builtins.filter (script: script != null) (map scriptOf list);

  # --- Variables -------------------------------------------------------

  variable = name: drv: drv.env.${name} or "";

  # The words of a derivation's variable, and its lines each stripped.
  wordsOf = name: drv: words (variable name drv);
  linesOf = name: drv: map strip (lines (variable name drv));

  # The words of a derivation's variable that start with one of the
  # prefixes.
  wordsWith =
    name: prefixes: drv:
    builtins.filter (word: builtins.any (prefix: hasPrefix prefix word) prefixes) (wordsOf name drv);
  flagsWith = wordsWith "configureFlags";

  # --- Rungs -----------------------------------------------------------

  # The tests every rung of the ladder starts with, of what it adds to the
  # rungs under it:
  #   names       the derivations it adds
  #   platform    the platform of all of them but the fetches
  #   leaves      the names of the fetches it adds, which are fixed-output
  #   copied      the files and directories of this repository its
  #               derivations read, once for each derivation that does
  #   texts       the texts evaluation writes that they read
  #   once        whether each file or directory is counted once however
  #               many derivations read it
  # The titles are those of the tests, each of which differs by rung.
  rung =
    {
      before,
      roots,
      titles,
      names,
      platform ? "i686-windows",
      leaves ? [ ],
      copied ? [ ],
      texts ? [ ],
      once ? false,
    }:
    let
      list = addedBy before roots;
    in
    {
      ${titles.names} = {
        expr = namesOf list;
        expected = sorted names;
      };
      ${titles.platform} = {
        expr = offPlatform platform list;
        expected = [ ];
      };
      ${titles.leaves} = {
        expr = leavesOf list;
        expected = {
          names = sorted leaves;
          allFixedFetches = true;
        };
      };
      ${titles.copied} = {
        expr = {
          copied = if once then copiedSourcesOnce list else copiedSources list;
          written = writtenSources list;
        };
        expected = {
          copied = sorted copied;
          written = sorted texts;
        };
      };
    };
}
