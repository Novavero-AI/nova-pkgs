# The recipe of a CMake project, which nova-nix init writes, or why there is
# none.
#
#   import ./cmake.nix { project = "C:/src/craft"; name = "craft"; }
#
# CMake says itself what a project needs and builds.  A look (cmake-look.sh)
# is a derivation that configures the project as its recipe does and keeps what
# CMake says: the calls with which the project's files ask for libraries, and
# the programs and DLLs of the build, and which of them its rules install.
# library-names.json and find-module-names.nix give the packages of the names
# asked for, and a look with those follows, until one asks for no more.
#
# The answer is a set, whose texts are for a person but for the expression:
#
#   refusal     why there is no recipe, or
#   found       what the project is,
#   notes       what the recipe leaves out, a list of strings, and
#   expression  the recipe, in which pkgs is the package set
#
# A released nova-nix passes project and name, reads these four and refuses an
# answer of any other form, so they keep their names and their types.  A new
# kind of answer is only for a nova-nix that asks for it by a new argument,
# which a set that does not know it ignores.
{
  # The project's folder, an absolute path, and its name, for a project that
  # gives CMake none.
  project,
  name,
  pkgs ? import ../. { },
  names ?
    let
      installed = builtins.fromJSON (builtins.readFile ../pkgs/library-names.json);
    in
    installed // { cmake = import ../pkgs/find-module-names.nix // installed.cmake; },
  # What a look with these inputs and flags keeps: the text of each file that
  # cmake-look.sh writes, by its name.
  look ? null,
  ...
}:
let
  inherit (builtins)
    all
    any
    concatMap
    concatStringsSep
    elem
    elemAt
    filter
    fromJSON
    head
    match
    pathExists
    readFile
    replaceStrings
    substring
    tail
    ;

  # -------------------------------------------------------------------------
  # Text and lists
  # -------------------------------------------------------------------------

  pieces =
    separator: text:
    filter (piece: builtins.isString piece && piece != "") (builtins.split separator text);
  lines = pieces "\r?\n";
  words = pieces "[^A-Za-z0-9_]+";
  # What the pattern's groups hold in each text that it matches.
  captured =
    pattern:
    concatMap (
      text:
      let
        groups = match pattern text;
      in
      if groups == null then [ ] else groups
    );
  letters = text: captured "(.)" (builtins.genList (at: substring at 1 text) 26);
  lower = replaceStrings (letters "ABCDEFGHIJKLMNOPQRSTUVWXYZ") (letters "abcdefghijklmnopqrstuvwxyz");
  startsWith = start: text: substring 0 (builtins.stringLength start) text == start;
  unique = builtins.foldl' (seen: x: if elem x seen then seen else seen ++ [ x ]) [ ];
  when = condition: list: if condition then list else [ ];

  # A text as part of a store path's name.
  storeName =
    text:
    substring 0 100 (
      concatStringsSep "" (captured "[.]*(.*)" [ (concatStringsSep "-" (pieces "[^A-Za-z0-9+._=-]+" text)) ])
    );

  # A file as a word of a shell command in an indented string of Nix.
  shellWord =
    file:
    if match "[A-Za-z0-9._][A-Za-z0-9._/+-]*" file != null then
      file
    else
      replaceStrings [ "''" "\${" ] [ "'''" "''\${" ] (pkgs.lib.escapeShellArg "./${file}");

  # -------------------------------------------------------------------------
  # The recipe
  # -------------------------------------------------------------------------

  # CMake's folder for the build, or another where a file has that name.
  buildFolder =
    let
      entries = builtins.readDir project;
      isTaken = entry: lower entry == "build" && entries.${entry} == "regular";
    in
    if any isTaken (builtins.attrNames entries) then "build-cmake" else "build";

  # The expression of a recipe.  path is that of the project's folder, and title
  # and phases are attributes of the derivation, a line each.
  recipe =
    { path, title, inputs, flags, phases }:
    let
      isTool = input: input == "pkg-config";
      listOf = items: "[ ${toString items} ]";
      packages = map (input: "pkgs.${input}");
      libraries = packages (filter (input: !isTool input) inputs);
      tools = packages ([ "cmake" "ninja" ] ++ filter isTool inputs);
    in
    ''
      pkgs.stdenv.mkDerivation {
        ${concatStringsSep "\n  " title}
        src = builtins.path {
          name = "source";
          path = ${path};
          # Without git's files, the link to an earlier result and any build
          # folder, which is one that holds a CMakeCache.txt.
          filter =
            path: type:
            !(builtins.elem (baseNameOf path) [ ".git" "CMakeCache.txt" ])
            && !(type == "symlink" && baseNameOf path == "result")
            && !(builtins.pathExists (path + "/CMakeCache.txt"));
        };
        ${concatStringsSep "\n  " (
          [ "nativeBuildInputs = ${listOf tools};" ]
          ++ when (libraries != [ ]) [ "buildInputs = ${listOf libraries};" ]
          ++ when (flags != [ ]) [ "cmakeFlags = ${listOf (map (flag: "\"${flag}\"") flags)};" ]
          ++ when (buildFolder != "build") [ "cmakeBuildDir = \"${buildFolder}\";" ]
          ++ phases
        )}
      }
    '';

  # The look with that recipe, whose phases it takes the place of.
  lookAt =
    { inputs, flags, unpacks }:
    let
      text = recipe {
        inherit inputs flags;
        path = "project";
        title = [ "name = \"cmake-look\";" ];
        phases = [ ];
      };
      derivation = import (builtins.toFile "recipe.nix" "{ pkgs, project }: ${text}") {
        inherit pkgs project;
      };
      seen = derivation.overrideAttrs (_: {
        configurePhase = "source \"${./cmake-look.sh}\"";
        inherit unpacks;
        dontBuild = true;
        dontInstall = true;
        dontFixup = true;
      });
    in
    file: builtins.unsafeDiscardStringContext (readFile "${seen}/${file}");

  # -------------------------------------------------------------------------
  # What a project asks for
  # -------------------------------------------------------------------------

  # An ask is for one library, by any of the names wanted: the variable that is
  # to hold it, where that is, whether CMake finds none, and the package the
  # set has for it, in a list.  The package is null where CMake finds the
  # library with the toolchain alone.  Windows finds the file of a CMake
  # package whatever the case of its name.
  ask =
    kind: wanted: variable: place: absent:
    let
      known = names.${kind};
      alike = wanted: filter (name: lower name == lower wanted) (builtins.attrNames known);
      has = concatMap (
        name: if known ? ${name} then [ name ] else when (kind == "cmake") (alike name)
      ) wanted;
    in
    {
      inherit variable place absent;
      library = head (wanted ++ [ variable ]);
      package = when (has != [ ]) [ known.${head has} ];
    };

  pkgConfigOptions = [
    "REQUIRED"
    "QUIET"
    "NO_CMAKE_PATH"
    "NO_CMAKE_ENVIRONMENT_PATH"
    "IMPORTED_TARGET"
    "GLOBAL"
  ];
  repositories = [ "GIT_REPOSITORY" "HG_REPOSITORY" "SVN_REPOSITORY" "CVS_REPOSITORY" ];
  # Whether a content is declared to come from elsewhere: the URL of an archive
  # may be a file of the project.
  isRemote =
    { rest, ... }: any (word: elem word repositories || match "[A-Za-z]+://.*" word != null) rest;

  say =
    text: items: advice:
    when (items != [ ]) [ "${text}: ${concatStringsSep ", " (unique items)}${advice}" ];

  # The folders .gitmodules names that hold nothing.
  emptySubmodules =
    let
      file = project + "/.gitmodules";
      isEmpty =
        folder: !pathExists (project + "/${folder}") || builtins.readDir (project + "/${folder}") == { };
    in
    when (pathExists file) (
      filter isEmpty (captured "[ \t]*path[ \t]*=[ \t]*(.*[^ \t])[ \t]*" (lines (readFile file)))
    );
  submodules =
    say "the folders of these git submodules are empty" emptySubmodules
      "; git submodule update --init --recursive fills them in a clone of the project";

  # -------------------------------------------------------------------------
  # The answer
  # -------------------------------------------------------------------------

  # From a look with these inputs and flags, or from one with what that look
  # asks for besides.
  answer =
    { inputs, flags, unpacks }@state:
    let
      read = (if look == null then lookAt else look) state;
      json = file: fromJSON (read file);

      works = read "status" == "0\n";
      errors = read "errors";
      cache = lines (read "cache");
      notFound = pieces ";" (read "not-found");
      unlinked = lines (read "unlinked");
      made = lines (read "built");

      calls = map (
        line:
        let
          call = fromJSON line;
          # A variable that is not set leaves a call no argument.
          arguments = concatMap (pieces ";") call.args ++ [ "" ];
        in
        {
          command = lower call.cmd;
          place = "${call.file}:${toString call.line}";
          first = head arguments;
          rest = tail arguments;
        }
      ) (lines (read "asked"));

      sought = filter (word: word != "NAMES" && word != "");
      asks = concatMap (
        { command, place, first, rest }:
        let
          modules = captured "([^<>= ]+).*" (filter (word: !(elem word pkgConfigOptions)) rest);
          noLibrary = elem "${first}:FILEPATH=${first}-NOTFOUND" cache;
          noModule = elem "${first}_FOUND:INTERNAL=" cache;
          # A project may include CMake's module for it with no find_package.
          pkgConfig = ask "cmake" [ "PkgConfig" ] first place false;
        in
        {
          find_package = [ (ask "cmake" [ first ] first place (elem first notFound)) ];
          # The other arguments, folders and options, have no package.
          find_library = [ (ask "link" (sought rest) first place noLibrary) ];
          pkg_check_modules = [ pkgConfig ] ++ map (module: ask "pkg-config" [ module ] module place noModule) modules;
          pkg_search_module = [ pkgConfig ] ++ when (modules != [ ]) [ (ask "pkg-config" modules first place noModule) ];
        }
        .${command} or [ ]
      ) calls;

      # The programs and files that the project's own calls do not find.  Of a
      # check for several headers it is the variable that CMake sets for them all.
      unfound = concatMap (
        { command, first, rest, ... }:
        if startsWith "check_include" command then
          map (variable: if variable == head rest then first else variable) (
            filter (word: elem "${word}:INTERNAL=" cache) rest
          )
        else
          when (
            elem command [ "find_program" "find_path" "find_file" ]
            && any (type: elem "${first}:${type}=${first}-NOTFOUND" cache) [ "PATH" "FILEPATH" ]
          ) [ (head (sought rest ++ [ first ])) ]
      ) calls;

      model = head (json "codemodel.json").configurations;
      targets = map (target: target // json "reply/${target.jsonFile}") model.targets;
      # The programs and DLLs that are built, each with its file.
      built = concatMap (
        target:
        let
          files = map ({ path, ... }: path) (target.artifacts or [ ]);
        in
        when (elem target.type [ "EXECUTABLE" "SHARED_LIBRARY" "MODULE_LIBRARY" ] && any (file: elem file made) files) (
          map (file: target // { inherit file; }) (filter (file: baseNameOf file == target.nameOnDisk) files)
        )
      ) targets;
      isMade =
        library:
        any (file: elem (baseNameOf file) [ "lib${library}.a" "lib${library}.dll.a" "${library}.lib" ]) made;
      # What a link line names, the build does not make, and only the linker
      # looks for, in vain.
      links = concatMap (
        target:
        map (library: ask "link" [ library ] library "linked by ${target.name}" true) (
          filter (library: elem library unlinked && !isMade library) (
            captured "-l(.+)" (
              concatMap ({ fragment, ... }: pieces " " fragment) target.link.commandFragments or [ ]
            )
          )
        )
      ) built;

      needed = if works then asks ++ links else asks;
      next = {
        inputs = builtins.sort builtins.lessThan (
          unique (inputs ++ filter (package: package != null) (concatMap ({ package, ... }: package) needed))
        );
        # CMake names the flag to a project that is written for a CMake too old.
        flags =
          let
            named = captured "(-DCMAKE_POLICY_VERSION_MINIMUM=[0-9.]+)" (pieces "[ \r\n]+" errors);
          in
          if works || flags != [ ] || named == [ ] then flags else [ (head named) ];
        # FetchContent may unpack where all that it wants is in the project.
        unpacks = unpacks || fetched != [ ] && !(any isFetched fetched);
      };

      # -----------------------------------------------------------------------
      # Why there is no recipe
      # -----------------------------------------------------------------------

      # An apostrophe in a word is of it, and one around it a quote.
      errorWords = pieces "'*[^A-Za-z0-9_']+'*" errors;
      mentioned = text: words text != [ ] && all (word: elem word errorWords) (words text);
      # What FetchContent asks for is a download where it finds none, and named so.
      isFetching = { place, ... }: startsWith "FetchContent.cmake:" place;
      # The asks for what the set lacks, the first for each library.
      lacking = builtins.foldl' (
        seen: ask:
        if
          ask.package != [ ]
          || isFetching ask
          || any ({ library, ... }: lower library == lower ask.library) seen
        then
          seen
        else
          seen ++ [ ask ]
      ) [ ];
      # A library that is linked by name alone may be one of a download.
      missing = lacking (
        if works then
          when (downloads == [ ]) links
        else
          filter ({ library, variable, ... }: mentioned library || mentioned variable) asks
      );

      callsOf = command: filter (call: call.command == command) calls;
      # A step of ExternalProject_Add writes a file of this name.
      downloaded = { first, ... }: any (file: baseNameOf file == "${first}-download") made;
      fetched = lines (read "fetched");
      # The first declaration of a content is the one that counts.
      isFetched =
        content:
        let
          declared = filter ({ first, ... }: lower first == lower content) (callsOf "fetchcontent_declare");
        in
        declared == [ ] || isRemote (head declared);
      downloads =
        filter isFetched fetched
        ++ map ({ first, ... }: first) (
          filter (call: isRemote call && (!works || downloaded call)) (
            callsOf "externalproject_add" ++ when unpacks (callsOf "fetchcontent_declare")
          )
        )
        ++ when (!works) (map ({ rest, ... }: head rest) (callsOf "file"));

      reasons =
        say "nova-pkgs does not have what the project needs" (map (
          { library, place, ... }: "${library} (${place})"
        ) missing) ""
        ++ when (!works && any (path: mentioned (baseNameOf path)) emptySubmodules) submodules
        ++ say "the project downloads these when it is configured or built, which nova-nix init does not pin" downloads ""
        ++ when (!works) [ "the project does not build:\n\n${errors}" ];

      # -----------------------------------------------------------------------
      # What the package holds
      # -----------------------------------------------------------------------

      # The root project's own, or that of every project in it where the root
      # has no program or DLL: a library that a project brings along builds
      # programs of its own.
      isOwn = { projectIndex, ... }: projectIndex == 0;
      own = if any isOwn built then filter isOwn else (all: all);
      # Where only a project that it brings along has install rules, they are for
      # that one, and the recipe does not run them.
      rules = concatMap ({ jsonFile, ... }: (json "reply/${jsonFile}").installers) (own model.directories);
      installed = when (rules != [ ]) (lines (read "installed"));
      # One may need more than the name of a file that the build makes.
      stopped = when (rules != [ ]) (pieces "[ \r\n]+" (read "stopped"));
      isInstalled = { file, ... }: elem file installed;
      # Rules that install what a target of the project makes, or the CMake
      # files of a library, say what of the build is to be installed.  Others
      # may be for data alone.
      decided =
        any (target: any ({ path, ... }: elem path installed) (target.artifacts or [ ])) (own targets)
        || any ({ type, ... }: type == "export") rules;
      start = filter (target: !decided || isInstalled target) (own built);

      # Those with the DLLs that they need, of whichever project.
      byId = builtins.listToAttrs (map (target: { name = target.id; value = target; }) targets);
      keysOf = map ({ id, ... }: { key = id; });
      reached = map ({ key }: key) (
        builtins.genericClosure {
          startSet = keysOf start;
          operator = { key }: keysOf (byId.${key}.dependencies or [ ]);
        }
      );
      started = map ({ id, ... }: id) start;
      isPacked = { id, type, ... }: elem id started || type != "EXECUTABLE" && elem id reached;
      # Those that no rule installs are copied into one folder, which has room
      # for one of a name.
      wanted = builtins.groupBy ({ nameOnDisk, ... }: lower nameOnDisk) (
        when (stopped == [ ]) (filter (target: !isInstalled target) (filter isPacked built))
      );
      copied = map head (builtins.attrValues wanted);
      twins = concatMap tail (builtins.attrValues wanted);

      copy = [ "  mkdir -p \"$out/bin\"" ] ++ map ({ file, ... }: "  cp ${shellWord file} \"$out/bin\"") copied;
      phases =
        if copied == [ ] then
          [ ]
        else if installed == [ ] then
          [ "installPhase = ''" "  runHook preInstall" ] ++ copy ++ [ "  runHook postInstall" "'';" ]
        else
          [ "postInstall = ''" ] ++ copy ++ [ "'';" ];

      left = when (stopped == [ ]) (
        filter (target: !isPacked target && !isInstalled target) built
      );
      isInner = { projectIndex, ... }: any isOwn built && projectIndex != 0;
      notes =
        say "CMake does not find these, and configures the project without them" (
          map ({ library, ... }: library) (filter (ask: ask.absent && !isFetching ask) asks) ++ unfound
        ) ""
        ++ say "the project builds these, which its install rules leave out" (map (
          { nameOnDisk, ... }: nameOnDisk
        ) (filter (target: !isInner target) left)) ""
        ++ say "the project builds these for a project inside it, and they are not in the package" (map (
          { nameOnDisk, projectIndex, ... }: "${nameOnDisk} (${(elemAt model.projects projectIndex).name})"
        ) (filter isInner left)) ""
        ++ say "the project builds more than one program or DLL of a name, and these are not in the package" (map (
          { file, ... }: file
        ) twins) ""
        ++ when (pathExists (project + "/CMakePresets.json")) [
          "the project has a CMakePresets.json, whose presets the recipe does not use"
        ]
        ++ when (stopped != [ ]) [
          "the project's install rules need more than init can try them with, so what they leave out is not known: ${toString stopped}"
        ]
        ++ when (installed == [ ] && stopped == [ ]) [
          "no install rule of the project's own puts a file in the package, so it holds the programs and DLLs alone, and no file that they read when they run"
        ]
        ++ submodules;

      # CMake calls a project that does not name itself Project.
      named = concatStringsSep "" (captured "CMAKE_PROJECT_NAME:[A-Z]*=(.*)" cache);
      pname = head (
        filter (name: name != "") (map storeName ((if named == "Project" then [ ] else [ named ]) ++ [ name "project" ]))
      );
      version = storeName (concatStringsSep "" (captured "CMAKE_PROJECT_VERSION:[A-Z]*=(.*)" cache));
    in
    if next != state then
      answer next
    else if reasons != [ ] then
      { refusal = concatStringsSep "\n" reasons; }
    else if installed == [ ] && stopped == [ ] && copied == [ ] then
      { refusal = "the project builds no program and no DLL and installs no file, so its package would be empty"; }
    else
      {
        found = "a CMake project, ${pname}${if version == "" then "" else " ${version}"}";
        inherit notes;
        expression = recipe {
          path = "./.";
          title =
            if version == "" then
              [ "name = \"${pname}\";" ]
            else
              [ "pname = \"${pname}\";" "version = \"${version}\";" ];
          inherit inputs flags phases;
        };
      };
in
answer {
  inputs = [ ];
  flags = [ ];
  unpacks = false;
}
