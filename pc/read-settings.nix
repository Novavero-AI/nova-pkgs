# read { known, settings }
#
# What a person's settings say, checked: a set with every name of known.  Where
# settings, or the settings it imports, have a name that known lacks, a value of
# another type, a string that names something in the store, or two values for one
# thing, the evaluation stops and says where.  What is in the store is there only
# where something built it, and of what settings name only a list of packages is
# built.
#
#   settings   a set, or the path of a file that gives one.  `imports` in it is
#              a list of more of them.
#   known      by name, the type of what may be set, or a set of further names
#
# A type makes one value of the definitions of a setting, one from each set that
# has it.  A definition is the setting's whole name, its position in a file, null
# where Nix has none, and its value.
let
  inherit (builtins)
    all
    any
    attrNames
    attrValues
    concatLists
    concatMap
    concatStringsSep
    elem
    elemAt
    filter
    foldl'
    genList
    hasContext
    head
    isAttrs
    isBool
    isFunction
    isList
    isPath
    isString
    listToAttrs
    mapAttrs
    match
    stringLength
    substring
    tail
    typeOf
    unsafeGetAttrPos
    ;

  refuse = problem: throw "pkgs.pc: ${problem}";

  isPackage = value: value.type or null == "derivation";

  kindOf =
    value:
    if isBool value then
      (if value then "true" else "false")
    else
      {
        float = "a number with a fraction";
        int = "a number";
        lambda = "a function";
        list = "a list";
        null = "null";
        path = "a path";
        set = if isPackage value then "a package" else "a set";
        string = "a string";
      }
      .${typeOf value};

  # The same, with the kinds of what a list or a set has in it.
  shapeOf =
    value:
    if isList value && value != [ ] then
      "a list with ${concatStringsSep " and " (kindsIn value)} in it"
    else if kindOf value == "a set" then
      "{ ${concatStringsSep "" (map (name: "${written name} = ${kindOf value.${name}}; ") (attrNames value))}}"
    else
      kindOf value;

  kindsIn =
    list:
    attrNames (
      listToAttrs (
        map (value: {
          name = kindOf value;
          value = null;
        }) list
      )
    );

  # Whether a value has a string in it that names something in the store.
  namesTheStore =
    value:
    if isString value then
      hasContext value
    else if isList value then
      any namesTheStore value
    else
      isAttrs value && any namesTheStore (attrValues value);

  # A name as Nix has it in a set.
  written =
    name: if match "[A-Za-z_][A-Za-z0-9_'-]*" name != null then name else builtins.toJSON name;

  whereIs =
    { position, ... }:
    if position == null then "" else " (${position.file}:${toString position.line})";

  # How many letters are put in, taken out or changed to make one name of
  # another.
  distance =
    from: to:
    let
      size = stringLength to;
      least = foldl' (a: b: if b < a then b else a);
      # What it takes to make each beginning of to, given what it takes from one
      # letter less of from.
      withLetter =
        before: letter:
        foldl' (
          row: i:
          row
          ++ [
            (least (elemAt row i + 1) [
              (elemAt before (i + 1) + 1)
              (elemAt before i + (if substring i 1 to == letter then 0 else 1))
            ])
          ]
        ) [ (head before + 1) ] (genList (i: i) size);
      letters = genList (i: substring i 1 from) (stringLength from);
    in
    elemAt (foldl' withLetter (genList (i: i) (size + 1)) letters) size;

  # The names that a misspelled one may stand for: at most a third of its
  # letters are wrong.
  near = name: filter (other: distance name other * 3 <= stringLength name);

  # The definitions of a name in the values of these.
  within =
    definitions: name:
    concatMap (
      { setting, value, ... }:
      if value ? ${name} then
        [
          {
            setting = if setting == "" then written name else "${setting}.${written name}";
            position = unsafeGetAttrPos name value;
            value = value.${name};
          }
        ]
      else
        [ ]
    ) definitions;

  checked =
    takes: isRight:
    map (
      { setting, value, ... }@definition:
      if isRight value then
        value
      else
        refuse "${setting} takes ${takes}, not ${shapeOf value}${whereIs definition}"
    );

  # The same for a value that goes to the PC as it is.
  checkedForPC =
    takes: isRight: definitions:
    checked takes isRight (
      map (
        { setting, value, ... }@definition:
        if isRight value && namesTheStore value then
          refuse "${setting} names a package or a file in the store, which nothing builds or keeps for it${whereIs definition}"
        else
          definition
      ) definitions
    );

  types = {
    # A value that isRight accepts, null where there is no definition.  takes
    # says in words which those are.
    one =
      takes: isRight: definitions:
      let
        values = checkedForPC takes isRight definitions;
        first = head values;
        others = filter ({ value, ... }: value != first) definitions;
      in
      if values == [ ] then
        null
      else if others == [ ] then
        first
      else
        refuse "${(head definitions).setting} has one value${whereIs (head definitions)} and another${whereIs (head others)}";

    string = types.one "a string" isString;

    listOfStrings =
      definitions:
      concatLists (
        checkedForPC "a list of strings" (value: isList value && all isString value) definitions
      );

    listOfPackages =
      definitions:
      concatLists (
        checked "a list of packages" (value: isList value && all isPackage value) definitions
      );

    # A set of any names, whose values are of the type.
    setOf =
      type: definitions:
      mapAttrs (name: _: type (within definitions name)) (
        foldl' (names: set: names // set) { } (checked "a set" isAttrs definitions)
      );
  };

  # The same for a set in which each name has a type of its own.
  group =
    known: definitions:
    let
      sets = checked "a set" isAttrs definitions;
      unknown = concatMap (set: filter (name: !(known ? ${name})) (attrNames set)) sets;
      wrong = head (within definitions (head unknown));
      meant = near (head unknown) (attrNames known);
    in
    if unknown == [ ] then
      mapAttrs (
        name: type: (if isFunction type then type else group type) (within definitions name)
      ) known
    else
      refuse "there is no setting ${wrong.setting}${whereIs wrong}${
        if meant == [ ] then
          ", only ${concatStringsSep ", " (attrNames known)}"
        else
          "; did you mean ${concatStringsSep " or " meant}?"
      }";

  # The sets that make up the settings, each after those it imports.  importers
  # has the files that led to these, the first one first.
  definitionsIn =
    importers: settings:
    let
      file = toString settings;
      set = if isPath settings then import settings else settings;
      imports = set.imports or [ ];
      isSettings = value: isPath value || isAttrs value;
    in
    if isPath settings && elem file importers then
      refuse "${file} imports itself${through (after file importers)}"
    else if !isAttrs set then
      refuse "${if isPath settings then file else "what it is given"} is ${kindOf set}, and settings are a set"
    else if !(isList imports && all isSettings imports) then
      refuse "imports takes a list of files and sets, such as [ ./work.nix ], not ${shapeOf imports}${
        whereIs { position = unsafeGetAttrPos "imports" set; }
      }"
    else
      concatMap (definitionsIn (importers ++ (if isPath settings then [ file ] else [ ]))) imports
      ++ [
        {
          setting = "";
          position = null;
          value = removeAttrs set [ "imports" ];
        }
      ];

  after = file: files: if head files == file then tail files else after file (tail files);
  through = files: if files == [ ] then "" else " through ${concatStringsSep " and " files}";
in
{
  inherit types;
  __functor = _: { known, settings }: group known (definitionsIn [ ] settings);
}
