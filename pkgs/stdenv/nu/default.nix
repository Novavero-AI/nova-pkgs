# nuStdenv: a stdenv whose builder is Nushell, with the phases of nixpkgs'.
#
#   { nuStdenv, cmake, zlib }:
#   nuStdenv.mkDerivation {
#     pname = "foo"; version = "1.0"; src = ...;
#     nativeBuildInputs = [ cmake ]; # tools: programs on PATH, and their phases
#     buildInputs = [ zlib ];        # libraries: headers, import libraries, .pc
#                                    # files and DLLs, and programs on PATH
#     propagatedBuildInputs = [ ];   # libraries of every package that takes this
#     doCheck = true;                # run the tests, which need:
#     nativeCheckInputs = [ ];       # tools, and
#     checkInputs = [ ];             # libraries of the tests alone
#     configurePhase.flags = [ "-DFOO=ON" ];
#     postInstall = ''
#       cp extra.txt $env.out
#     '';
#   }
#
# Every package has one list of phases, setup.sh's, in its order:
#
#   unpack        unpacks src, or copies it, and goes there; dontUnpack skips it
#   patch         applies patches; dontPatch
#   configure     ./configure, where there is one; dontConfigure
#   build         make; dontBuild
#   check         make check, or make test; runs with doCheck
#   install       make install; dontInstall
#   fixup         license files, setupHook and the paths of DLLs; dontFixup
#   installCheck  make installcheck; runs with doInstallCheck
#   dist          make dist; runs with doDist
#
# The names are nixpkgs', and so is what they do: nativeCheckInputs and checkInputs
# are inputs of a build with doCheck and of no other, and nativeInstallCheckInputs
# and installCheckInputs of one with doInstallCheck.  A tool's libraries are not the package's: its headers
# and import libraries are not found, and a program that imports a DLL which only a
# tool has stops the build.
#
# A tool may provide phases in place of these, as cmake does configure, build,
# check and install: its package has them as providesPhases, a value, so the
# phases are known before the build, and
#   nova-nix eval --strict --expr '(import ./. { }).foo.phaseNames'
# shows them.  Two tools that provide one phase stop the build, unless the package
# sets that phase.  dontUsePhasesOf = [ cmake ] takes a tool without its
# phases, and phaseDefaults = { build = ...; } is what a builder such as
# buildRustPackage gives.
#
# A package changes a phase by attributes, there or in overrideAttrs:
#
#   buildPhase = '' ... '';           nu code in place of the phase's
#   configurePhase.flags = [ ... ];   settings of the phase, typed: each is a flag
#                                     of its nu command, buildType as --build-type
#   preBuild, postBuild = '' ... '';  code before and after it, whoever wrote the
#                                     phase; preUnpack runs in the build
#                                     directory and postUnpack in the source's
#   preBuildPhases = [ ... ];         phases before it, which nuStdenv.phase
#                                     makes: also prePhases, preConfigurePhases,
#                                     preInstallPhases, preFixupPhases,
#                                     preDistPhases and postPhases
#   phases = [ ... ];                 the whole list, which nothing adds to
#
# An attribute that is named as one of these and names no phase of the package
# stops the build, so a misspelled one is not lost.
#
# The build runs one nu script, the driver, which nuStdenv writes: it calls each
# phase in turn, and takes the package's own code from files beside it.  All of
# it is one scope, so what a phase's code defines by let, mut or def, its working
# directory and its environment are there for the code of the phases after it.
# The flags of a phase are a variable of that scope, configureFlags, buildFlags,
# checkFlags, installFlags, installCheckFlags and distFlags, a mutable list of
# strings that the driver gives the phase, so the code before a phase can add
# what is known only in the build:
#
#   preConfigure = ''
#     let version = open --raw VERSION | str trim
#     $configureFlags ++= [ $"-DVERSION=($version)" ]
#   '';
#
# The environment holds what programs read, as PATH and CC, and $env.out,
# $env.src and $env.build (std.nu); what one program is to read, with-env gives
# to that one.
#
# Nushell parses the driver whole, with those files, before any phase runs, so a
# variable that is not there, a flag the phase does not declare or a value of a
# type it does not take stops the build before it starts.  The driver and the
# files are attributes of the package, which show what the build runs:
#   nova-nix eval --raw --expr '(import ./. { }).foo.driver'
#   nova-nix eval --strict --expr '(import ./. { }).foo.phaseFiles'
#
# Nushell gives an error in a package's own code by the Nix file, the attribute
# and the line of the code, as "package.nix - postInstall.nu:3:4".
# tools\nu-stdenv-build, which takes what nova-nix build takes, gives it by the
# line of the Nix file.
#
# The attributes reach the builder as structured attributes, the JSON file
# NIX_ATTRS_JSON_FILE names, with the types they have in Nix, and a phase reads
# them from $env.build.attrs.  A store path belongs there and not in the code of
# a phase, since a nu string in double quotes takes its backslashes for escapes.
{
  lib,
  nushell-minimal,
  stdenv,
  binutils-native-x86_64,
  dllpath,
  rustPlatform,
  gcc-native-x86_64,
  mingw-w64-pthreads,
  unusedPrebuilt,
}:
let
  inherit (builtins)
    concatStringsSep
    filter
    genList
    head
    isAttrs
    isBool
    isFloat
    isFunction
    isInt
    isList
    isPath
    isString
    length
    map
    replaceStrings
    split
    stringLength
    substring
    toJSON
    ;

  upper = [ "A" "B" "C" "D" "E" "F" "G" "H" "I" "J" "K" "L" "M" "N" "O" "P" "Q" "R" "S" "T" "U" "V" "W" "X" "Y" "Z" ];
  lower = [ "a" "b" "c" "d" "e" "f" "g" "h" "i" "j" "k" "l" "m" "n" "o" "p" "q" "r" "s" "t" "u" "v" "w" "x" "y" "z" ];

  # buildType -> build-type, the spelling of a nu flag.
  kebab =
    name:
    concatStringsSep "" (
      map (part: if isList part then "-" + replaceStrings upper lower (head part) else part) (
        split "([A-Z])" name
      )
    );

  # cmake-build -> cmakeBuild, the spelling of a Nix attribute.
  camel =
    name:
    concatStringsSep "" (
      map (part: if isList part then replaceStrings lower upper (head part) else part) (
        split "-(.)" name
      )
    );

  # A string as a nu raw string, which has no escapes, so a Windows path's
  # backslashes stay as they are.
  rawString =
    s:
    if builtins.match ".*'#.*" s != null then
      throw "nuStdenv: the string ${toJSON s} holds '#, which a nu raw string cannot"
    else
      "r#'${s}'#";

  # A Nix value as the nu literal of the same value: a string or a path as
  # a string, a derivation as its output path, a list as a list and an
  # attribute set as a record.
  toNu =
    v:
    if isString v then
      rawString v
    else if isPath v then
      rawString "${v}"
    else if isBool v then
      (if v then "true" else "false")
    else if isInt v || isFloat v then
      toString v
    else if v == null then
      "null"
    else if isList v then
      "[" + concatStringsSep ", " (map toNu v) + "]"
    else if isAttrs v && v ? outPath then
      rawString "${v}"
    else if isAttrs v then
      "{" + concatStringsSep ", " (map (k: "${toJSON k}: ${toNu v.${k}}") (builtins.attrNames v)) + "}"
    else
      throw "nuStdenv: a function has no nu literal";

  # The flags a phase is called with: a true switch as --name, a false one
  # left out, and any other value as --name <literal>.
  toFlags =
    args:
    concatStringsSep "" (
      map (
        k:
        let
          v = args.${k};
        in
        if v == true then
          " --${kebab k}"
        else if v == false then
          ""
        else
          # In parentheses, so that Nushell parses the value as an
          # expression and checks its type against the flag's: a bare
          # argument to a string flag is taken as a string, whatever it
          # looks like.
          " --${kebab k} (${toNu v})"
      ) (builtins.attrNames args)
    );

  isPhase = p: isAttrs p && (p.__nuPhase or false);

  # mkPhase { name, module, after ? [ ], takesFlags ? false }: the phase a
  # command of a nu module runs.  name is the phase's name in the build's log, in
  # `after` and in the attributes that change it, and module a .nu file that
  # exports the command phase, which the driver calls by the module's name, the
  # file's less .nu, as `unpack phase`, since Nushell's own name for a module's
  # main command is main.  takesFlags says that the command has a --flags of
  # strings, which the driver gives it from a variable (flagsOf).  The phase can
  # be called with an attribute set of flags, which add to those it has.
  mkPhase =
    {
      name,
      module,
      after ? [ ],
      takesFlags ? false,
    }:
    let
      base = builtins.unsafeDiscardStringContext (baseNameOf "${module}");
      command = substring 0 (stringLength base - 3) base;
      make = args: {
        __nuPhase = true;
        inherit
          name
          command
          after
          args
          takesFlags
          ;
        __functor = _self: more: make (args // more);
        use = "use ${rawString "${module}"}";
      };
    in
    make { };

  # phase name code: a phase of the package's own, nu code, which the driver
  # takes from a file of its own (see fileOf).  Nushell parses it with the
  # driver.
  phase = name: code: {
    __nuPhase = true;
    inherit name code;
    after = [ ];
    takesFlags = false;
  };

  # A phase's module and those it uses, by name, copied to the store as a
  # directory of its own, in which each keeps its file name, which names its
  # command.  So a change to one phase rebuilds the packages that run it and no
  # others.
  moduleDir =
    names:
    builtins.path {
      name = "nu-phase";
      path = ./phases;
      filter = path: _type: builtins.elem (baseNameOf path) (map (name: "${name}.nu") names);
    };

  # The toolchain by the paths of its programs: the stdenv's cc, whose
  # wrappers are programs that give the compilers, the linker and windres
  # the flags every build of the stdenv gets, binutils' others, and dllpath,
  # which reads and writes the paths a program imports its DLLs by.
  toolchain = {
    cc = "${stdenv.cc}/bin/gcc.exe";
    cxx = "${stdenv.cc}/bin/g++.exe";
    ld = "${stdenv.cc}/bin/ld.exe";
    windres = "${stdenv.cc}/bin/windres.exe";
    ar = "${binutils-native-x86_64}/bin/ar.exe";
    ranlib = "${binutils-native-x86_64}/bin/ranlib.exe";
    strip = "${binutils-native-x86_64}/bin/strip.exe";
    objdump = "${binutils-native-x86_64}/bin/objdump.exe";
    dllpath = "${dllpath}/bin/dllpath.exe";
    make = "${stdenv.tools}/bin/make.exe";
    bash = "${stdenv.tools}/bin/bash.exe";
  };

  # The DLLs every Windows has, which a program imports by name: the list of
  # the bash stdenv, read from the hook that holds it, so the two agree.
  systemDlls =
    let
      hook = builtins.readFile ../windows/setup-hooks/bundle-dlls.sh;
      list = head (builtins.elemAt (split "windowsSystemDlls=\"([^\"]*)\"" hook) 1);
    in
    filter (word: isString word && word != "") (split "[^A-Za-z0-9._-]+" list);

  # The phases nuStdenv defines, each a module of ./phases, by the module's name:
  # phases.cmakeBuild is the build phase of cmake-build.nu.  The ones that work
  # on what another made name it, so a list that leaves it out or has them the
  # wrong way round stops the build.
  phases = builtins.listToAttrs (
    map (p: {
      name = camel p.module;
      value = mkPhase {
        name = p.name or p.module;
        after = p.after or [ ];
        takesFlags = p.takesFlags or false;
        module = "${moduleDir ([ p.module ] ++ p.uses or [ ])}/${p.module}.nu";
      };
    }) [
      { module = "unpack"; }
      { module = "patch"; }
      { module = "configure"; uses = [ "common" ]; takesFlags = true; }
      { module = "make-build"; name = "build"; uses = [ "common" ]; takesFlags = true; }
      { module = "make-check"; name = "check"; uses = [ "common" "make-build" ]; after = [ "build" ]; takesFlags = true; }
      { module = "make-install"; name = "install"; uses = [ "common" "make-build" ]; takesFlags = true; }
      { module = "make-install-check"; name = "installCheck"; uses = [ "common" "make-build" ]; after = [ "install" ]; takesFlags = true; }
      { module = "make-dist"; name = "dist"; uses = [ "common" "make-build" ]; takesFlags = true; }
      { module = "cmake-configure"; name = "configure"; uses = [ "common" ]; takesFlags = true; }
      { module = "cmake-build"; name = "build"; after = [ "configure" ]; takesFlags = true; }
      { module = "cmake-check"; name = "check"; after = [ "build" ]; takesFlags = true; }
      { module = "cmake-install"; name = "install"; after = [ "build" ]; takesFlags = true; }
      { module = "cargo-build"; name = "build"; takesFlags = true; }
      { module = "cargo-install"; name = "install"; after = [ "build" ]; }
      { module = "fixup"; uses = [ "common" "license-files" "setup-hook" "dll-paths" ]; }
    ]
  );

  # The list every package has: a phase by its name, what runs where neither an
  # input nor the package says otherwise, and the attribute that turns it off or
  # on, with the slots of extra phases, each a list of them, between them.
  standard = [
    { slot = "prePhases"; }
    { name = "unpack"; default = phases.unpack; unless = "dontUnpack"; }
    { name = "patch"; default = phases.patch; unless = "dontPatch"; }
    { slot = "preConfigurePhases"; }
    { name = "configure"; default = phases.configure; unless = "dontConfigure"; }
    { slot = "preBuildPhases"; }
    { name = "build"; default = phases.makeBuild; unless = "dontBuild"; }
    { name = "check"; default = phases.makeCheck; when = "doCheck"; }
    { slot = "preInstallPhases"; }
    { name = "install"; default = phases.makeInstall; unless = "dontInstall"; }
    { slot = "preFixupPhases"; }
    { name = "fixup"; default = phases.fixup; unless = "dontFixup"; }
    { name = "installCheck"; default = phases.makeInstallCheck; when = "doInstallCheck"; }
    { slot = "preDistPhases"; }
    { name = "dist"; default = phases.makeDist; when = "doDist"; }
    { slot = "postPhases"; }
  ];
  slots = map (e: e.slot) (filter (e: e ? slot) standard);
  switches = map (e: e.unless or e.when) (filter (e: !(e ? slot)) standard);

  indexOf =
    name: list:
    let
      matches = filter (i: (builtins.elemAt list i).name == name) (genList (i: i) (length list));
    in
    if matches == [ ] then
      throw "nuStdenv: no phase named ${name} in [ ${concatStringsSep " " (map (p: p.name) list)} ]"
    else
      head matches;

  # Changing a list of phases, each refusing a phase name the list does
  # not hold, so an override cannot miss the phase it means to change.
  phaseLib = {
    replacePhase =
      name: new: list:
      let
        i = indexOf name list;
      in
      genList (j: if j == i then new else builtins.elemAt list j) (length list);
    removePhase =
      name: list:
      let
        i = indexOf name list;
      in
      filter (p: p.name != name) (builtins.seq i list);
    insertAfter =
      name: new: list:
      let
        i = indexOf name list;
      in
      builtins.concatLists (genList (j: [ (builtins.elemAt list j) ] ++ (if j == i then [ new ] else [ ])) (length list));
  };

  # The attributes that change a phase: cmake-build's are cmakeBuildPhase,
  # preCmakeBuild and postCmakeBuild.
  attributeOf = p: camel p.name + "Phase";
  hookOf =
    when: p:
    let
      name = camel p.name;
    in
    when + replaceStrings lower upper (substring 0 1 name) + substring 1 (-1) name;

  # Attributes that nuStdenv does not have, of the bash stdenv or likely to be tried,
  # for which std.nu says what to use; the build stops on them.
  renamed = [
    "inputs"
    "propagatedInputs"
    "propagatedNativeBuildInputs"
    "depsBuildBuild"
    "cmakeFlags"
    "configureFlags"
    "makeFlags"
    "buildFlags"
    "checkFlags"
    "installFlags"
  ];

  # The attributes of a package that are for its phases, by their names.
  phaseAttributesOf =
    attrs:
    filter (
      name:
      name != "dontUsePhasesOf"
      && (
        builtins.match ".+Phases?|(pre|post|do|dont)[A-Z].*" name != null || builtins.elem name renamed
      )
    ) (builtins.attrNames attrs);

  # What an attribute's value is, for the check and the messages.
  kindOf =
    v:
    if isString v then
      "code"
    else if isPhase v then
      "phase"
    else if isAttrs v && !(v ? outPath) then
      "settings"
    else if isList v && filter (p: !isPhase p) v == [ ] then
      "phases"
    else
      builtins.typeOf v;
  kindAt = attrs: name: if attrs ? ${name} then kindOf attrs.${name} else null;

  # Only a phase of a module has flags, so only one takes settings.
  takesSettings = p: p ? __functor;

  # The phase as the package's attribute for it changes it.  An attribute that
  # does not fit is left to the driver's check, whose message says why.
  withAttribute =
    attrs: p:
    let
      attribute = attributeOf p;
      value = attrs.${attribute};
      kind = kindAt attrs attribute;
    in
    if kind == "code" then
      phase p.name value // { inherit attribute; inherit (p) after; }
    else if kind == "phase" then
      value // { inherit (p) name after; }
    else if kind == "settings" && takesSettings p then
      p value // { settings = attribute; }
    else
      p;

  # The package's tools and its libraries, with those of its tests where it runs
  # them, as nixpkgs' mkDerivation adds them.
  testInputs =
    attrs: check: installCheck:
    (if attrs.doCheck or false == true then attrs.${check} or [ ] else [ ])
    ++ (if attrs.doInstallCheck or false == true then attrs.${installCheck} or [ ] else [ ]);
  toolsOf =
    attrs:
    attrs.nativeBuildInputs or [ ] ++ testInputs attrs "nativeCheckInputs" "nativeInstallCheckInputs";
  librariesOf =
    attrs: attrs.buildInputs or [ ] ++ testInputs attrs "checkInputs" "installCheckInputs";

  # The tools that provide phases, less those of dontUsePhasesOf, and the libraries
  # that do, which are tools in the wrong list.
  providersIn =
    list: attrs:
    let
      without = map (i: i.drvPath) (attrs.dontUsePhasesOf or [ ]);
    in
    filter (i: isAttrs i && i ? providesPhases && !(builtins.elem i.drvPath without)) list;
  providersOf = attrs: providersIn (toolsOf attrs) attrs;
  misplacedOf =
    attrs: providersIn (librariesOf attrs ++ attrs.propagatedBuildInputs or [ ]) attrs;

  # The package's phases, in order, each with the attribute that lists it, for a
  # phase of an attribute's list, and why it is skipped, or null.
  stepsOf =
    attrs:
    let
      own = attrs.phaseDefaults or { };
      provided = builtins.foldl' (all: i: i.providesPhases // all) { } (providersOf attrs);
      ofEntry =
        e:
        if e ? slot then
          map (p: {
            phase = withAttribute attrs p;
            list = e.slot;
            skipped = null;
          }) (if kindAt attrs e.slot == "phases" then attrs.${e.slot} else [ ])
        else
          let
            default = own.${e.name} or provided.${e.name} or e.default;
            # setupHook is a setting of the fixup, named as the bash stdenv's.
            base =
              if e.name == "fixup" && attrs ? setupHook then default { inherit (attrs) setupHook; } else default;
          in
          [
            {
              phase = withAttribute attrs base;
              list = null;
              skipped =
                if e ? unless then
                  (if attrs.${e.unless} or false == true then "${e.unless} is set" else null)
                else if attrs.${e.when} or false == true then
                  null
                else
                  "${e.when} is not set";
            }
          ];
      listed = attrs.phases;
    in
    if !(attrs ? phases) then
      builtins.concatMap ofEntry standard
    else if !isList listed then
      throw "nuStdenv.mkDerivation: ${attrs.name}'s phases is no list"
    else if filter (p: !isPhase p) listed != [ ] then
      throw "nuStdenv.mkDerivation: ${attrs.name}'s phases holds something that is not a phase (make one with nuStdenv.phase or nuStdenv.mkPhase)"
    else
      map (p: {
        phase = withAttribute attrs p;
        list = "phases";
        skipped = null;
      }) listed;

  # The driver's call that checks the package's attributes for its phases, for a
  # package that has any.
  attributeCheck =
    attrs: steps:
    let
      given = map (name: {
        inherit name;
        kind = kindOf attrs.${name};
      }) (phaseAttributesOf attrs);
      running = map (s: s.phase) steps;
      namesOf = list: toNu (map (p: camel p.name) list);
    in
    if given == [ ] then
      [ ]
    else
      [
        (
          "check-phase-attributes ${toNu given} ${namesOf running}"
          + " --settings ${namesOf (filter (p: takesSettings p || p ? attribute) running)}"
          + (if attrs ? phases then "" else " --slots ${toNu slots} --switches ${toNu switches}")
        )
      ];

  # The driver's calls that stop a build two of whose tools provide one phase,
  # which the package does not set itself, or that has a tool among the libraries.
  providerCheck =
    attrs:
    let
      providers = providersOf attrs;
      settled = name: attrs ? phaseDefaults.${name} || builtins.elem (kindAt attrs "${name}Phase") [ "code" "phase" ];
      check =
        e:
        let
          of = filter (i: i.providesPhases ? ${e.name}) providers;
        in
        if length of < 2 || settled e.name then
          [ ]
        else
          [ "refuse-providers ${rawString e.name} ${toNu (map (i: i.name) of)}" ];
    in
    if attrs ? phases then
      [ ]
    else
      (
        if misplacedOf attrs == [ ] then
          [ ]
        else
          [ "refuse-misplaced ${toNu (map (i: i.name) (misplacedOf attrs))}" ]
      )
      ++ builtins.concatMap check (filter (e: !(e ? slot)) standard);

  # The file, below the build directory, that the package's own code is written
  # to, and so the place Nushell's errors in it give: the Nix file that has the
  # code and the attribute, or the phase of a list, as
  # ".phases/pkgs/by-name/fo/foo/package.nix - postInstall.nu".  The lines are the
  # code's own, from 1.  The Nix file's line is left out, as it would put every
  # edit above the code into the derivation, and so is the directory the package
  # set is in, which differs between checkouts: a file outside the set gives its
  # name alone.
  fileOf =
    position: label:
    let
      slashes = replaceStrings [ "\\" ] [ "/" ];
      root = slashes (toString ../../..) + "/";
      file = slashes position.file;
      relative =
        if substring 0 (stringLength root) file == root then
          substring (stringLength root) (-1) file
        else
          baseNameOf file;
      safe = replaceStrings [ "\\" "/" ":" "*" "?" "\"" "<" ">" "|" ] (genList (_: "-") 9);
    in
    ".phases/${if position == null then "" else "${relative} - "}${safe label}.nu";

  # What the driver has for one step: `declare`, the lines for the variable of
  # the phase's flags, `run`, the lines that run the phase, and `files`, each file
  # they source: its path, code, and the position in the Nix file, or null where
  # that is not the code's own.
  renderStep =
    attrs: step:
    let
      p = step.phase;
      at = name: builtins.unsafeGetAttrPos name attrs;
      # A file whose code begins on the line after the position, an attribute's
      # that opens a string, or on that line itself.
      file = position: label: offset: code: {
        path = fileOf position label;
        code = code + "\n";
        position = if position == null || offset == null then null else {
          inherit (position) file;
          line = position.line + offset;
          # Written by nuStdenv for the setting at that line.
          generated = offset == 0;
        };
      };
      source = f: "source ${rawString f.path}";
      attributeFile = name: file (at name) name 1 attrs.${name};
      hook =
        when:
        let
          name = hookOf when p;
        in
        if kindAt attrs name == "code" then [ (attributeFile name) ] else [ ];
      pre = hook "pre";
      post = hook "post";

      variable = camel p.name + "Flags";
      declaration = "mut ${variable}: list<string> = (${toNu (p.args.flags or [ ])})";
      settings = if p ? settings then attrs.${p.settings} else { };
      # The flags of an attribute are declared in a file named after it.
      declared =
        if p.takesFlags && settings ? flags then
          [ (file (builtins.unsafeGetAttrPos "flags" settings) "${p.settings}.flags" 0 declaration) ]
        else
          [ ];

      call = "${p.command} phase${
        if p.takesFlags then " --flags \$${variable}" else ""
      }${toFlags (if p.takesFlags then builtins.removeAttrs p.args [ "flags" ] else p.args)}";
      others = if p.takesFlags then builtins.removeAttrs settings [ "flags" ] else settings;
      body =
        if p ? attribute then
          [ (attributeFile p.attribute) ]
        else if p ? code then
          [ (file (at (if step.list == null then attributeOf p else step.list)) p.name null p.code) ]
        else if others != { } then
          [ (file (at p.settings) p.settings 0 call) ]
        else
          [ ];
    in
    {
      files = declared ++ (if step.skipped == null then pre ++ body ++ post else [ ]);
      declare =
        if !p.takesFlags then
          [ ]
        else if declared != [ ] then
          map source declared
        else
          [ declaration ];
      run =
        if step.skipped != null then
          [ "phase skip ${rawString p.name} ${rawString step.skipped}" ]
        else
          [ "phase begin ${rawString p.name}" ]
          ++ map source pre
          ++ (if body == [ ] then [ call ] else map source body)
          ++ map source post
          ++ (if p.name == "install" then [ "check-installed" ] else [ ]);
    };

  # What the package's phases are to its derivation: the driver, the files it
  # sources, by path, the names of the phases that run, and the positions of the
  # files' code in the Nix files, which are for tools\nu-stdenv-build and not in
  # the derivation.
  #
  # The driver is the stdenv's own module, each phase module, the build's
  # environment from its inputs, the checks of the phase list, of the attributes
  # that change a phase and of the strings in the package's own code, and then,
  # in one scope, the variables of the phases' flags and the phases in order.
  planOf =
    attrs:
    let
      steps = stepsOf attrs;
      running = filter (s: s.skipped == null) steps;
      rendered = map (renderStep attrs) steps;
      files = builtins.concatMap (r: r.files) rendered;
      # The module of each phase that runs, and of each one that a package's own
      # code calls, as `make-install phase --targets [...]`.
      called = filter (
        p: filter (f: length (split "${p.command} phase" f.code) > 1) files != [ ]
      ) (builtins.attrValues phases);
      uses = builtins.foldl' (all: u: if builtins.elem u all then all else all ++ [ u ]) [ ] (
        map (p: p.use) (filter (p: p ? use) (map (s: s.phase) running) ++ called)
      );
      order = toNu (map (s: { inherit (s.phase) name after; }) steps);
    in
    {
      phaseNames = map (s: s.phase.name) running;
      phaseFiles = builtins.listToAttrs (
        map (f: {
          name = f.path;
          value = f.code;
        }) files
      );
      phasePositions = builtins.listToAttrs (
        map (f: {
          name = f.path;
          value = f.position;
        }) (filter (f: f.position != null) files)
      );
      driver = concatStringsSep "\n" (
        [
          "# The phases of ${attrs.name}, which nuStdenv wrote."
          "use ${rawString "${./std.nu}"} *"
          "use ${rawString "${moduleDir [ "common" ]}/common.nu"} *"
        ]
        ++ uses
        ++ [
          ""
          "build-setup"
          "check-phase-order ${order}"
        ]
        ++ providerCheck attrs
        ++ attributeCheck attrs steps
        ++ [
          "check-phase-strings"
          ""
          "try {"
        ]
        ++ builtins.concatMap (r: r.declare) rendered
        ++ builtins.concatMap (r: [ "" ] ++ r.run) rendered
        ++ [
          ""
          "phase end"
          "} catch {|error| phase failed $error }"
          ""
        ]
      );
    };

  mkDerivation = lib.makeMkDerivation (
    attrs:
    let
      plan = planOf attrs;
    in
    derivation (
      builtins.removeAttrs attrs (
        [
          "phases"
          "phaseDefaults"
          "dontUsePhasesOf"
          "setupHook"
          "nativeCheckInputs"
          "checkInputs"
          "nativeInstallCheckInputs"
          "installCheckInputs"
        ] ++ phaseAttributesOf attrs
      )
      // {
        inherit (plan) driver phaseFiles phaseNames;
        system = "x86_64-windows";
        __structuredAttrs = true;
        builder = "${nushell-minimal}/bin/nu.exe";
        args = [
          "--no-config-file"
          # A configuration directory that does not exist: the builder has no
          # profile, and Nushell reports an error when it finds no directory.
          "--config-home"
          "C:\\homeless-shelter"
          "${./builder.nu}"
        ];
        nativeBuildInputs = toolsOf attrs;
        buildInputs = librariesOf attrs;
        propagatedBuildInputs = attrs.propagatedBuildInputs or [ ];
        # What every build has on PATH: Nushell, the stdenv's bash, make and
        # busybox applets, and its compilers.
        baseInputs = [
          nushell-minimal
          stdenv.tools
          stdenv.cc
        ];
        patches = attrs.patches or [ ];
        # The files unpack removes from the archive (ci/unused-prebuilt.json).
        unusedPrebuilt = unusedPrebuilt (attrs.src or null);
        configSite = "${../windows/config.site}";
        # The toolchain, by the paths of its programs, and the DLLs of Windows.
        inherit toolchain systemDlls;
      }
    )
    // {
      inherit (plan)
        driver
        phaseFiles
        phaseNames
        phasePositions
        ;
      phases = map (s: s.phase) (stepsOf attrs);
      # What the package fetches, which ci/sources.nix collects.
      srcs = if (attrs.src or null) ? outputHash then [ attrs.src ] else [ ];
    }
  );

  buildRustPackage = import ./build-rust-package.nix {
    inherit
      mkDerivation
      phases
      rustPlatform
      stdenv
      binutils-native-x86_64
      gcc-native-x86_64
      mingw-w64-pthreads
      ;
  };
in
{
  inherit
    mkDerivation
    mkPhase
    phase
    phases
    toolchain
    buildRustPackage
    ;
  lib = phaseLib;
}
