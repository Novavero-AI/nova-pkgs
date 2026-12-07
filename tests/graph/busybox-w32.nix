# busybox-w32, read back as the build driver reads it: what busybox-w32 and
# tests/ladder/busybox.nix's checks add to the closure of tinycc-native,
# which compiles it.  The rung is full-source only if the leaves it adds are
# busybox-w32's release archive and the mingw-w64-crt sources it links, and
# it reads no input source but what evaluation writes as text and the
# package's own compatibility headers and generators.  Its script runs
# tinycc-native, so it names the headers that compiler reads in
# C_INCLUDE_PATH, and no C string literal it passes names a store path.
# replace writes a file unchanged when its match is missing, so every file an
# edit writes has a sum the script checks after the last edit.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  version = "FRP-6354-g5f09fb446";
  sourceCount = 336;
  crtSources = [
    "getopt.c"
    "mempcpy.c"
    "mingw_usleep.c"
    "strtok_r.c"
    "msvcr80plus_ftruncate64.c"
  ];
  tinyccRoots = [
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
  ];
  roots = tinyccRoots ++ [
    "pkgs.busybox-w32"
    "busybox.version"
    "busybox.configure-tools"
  ];

  added = g.addedBy tinyccRoots roots;
  busybox = g.derivationOf "pkgs.busybox-w32";
  script = g.scriptOf busybox;
  scriptLines = g.lines script;

  # Each kaem.runCommand adds its script, written by writeText as
  # <name>-builder.
  addedNames =
    [
      "busybox-w32-${version}.tgz"
      "configure-tools.sh"
    ]
    ++ crtSources
    ++ builtins.concatMap
      (name: [
        name
        "${name}-builder"
      ])
      [
        "busybox-w32-${version}"
        "busybox-w32-get-version"
        "busybox-w32-configure-tools"
      ];

  # The files the script edits, each by a line `replace --file <file> ...`.
  edited = g.unique (
    builtins.concatMap (
      line:
      let
        found = g.words line;
      in
      if
        builtins.length found >= 3 && builtins.elemAt found 0 == "replace" && builtins.elemAt found 1 == "--file"
      then
        [ (builtins.elemAt found 2) ]
      else
        [ ]
    ) scriptLines
  );

  # The sums the build checks, which busybox-w32's package writes as a file
  # of lines `<sha256>  <file>`.  The file reaches the build as an input
  # source of the derivation that writes the script, whose path is the path of
  # the text, so the lines the package spells are the lines the build reads
  # when the path is the path of their text.
  sumLines = builtins.concatMap (
    line:
    let
      found = builtins.match "[ ]*([0-9a-f]{64})  ([^ ]+)" line;
    in
    if found == null then [ ] else [ found ]
  ) (g.lines (builtins.readFile ../../pkgs/by-name/bu/busybox-w32/package.nix));
  sums = builtins.concatStringsSep "" (
    map (found: "${builtins.elemAt found 0}  ${builtins.elemAt found 1}\n") sumLines
  );
  summed = g.unique (map (found: builtins.elemAt found 1) sumLines);

  indices = predicate: builtins.filter (index: predicate (builtins.elemAt scriptLines index)) (
    builtins.genList (index: index) (builtins.length scriptLines)
  );
  checks = indices (line: g.hasPrefix "sha256sum --check " line);
  replaces = indices (line: g.hasPrefix "replace " line);
in
runTests (
  g.rung {
    before = tinyccRoots;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetches is i686-windows";
      leaves = "the leaves it adds are busybox-w32's archive and the mingw-w64-crt sources, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text and the package's own sources";
    };
    names = addedNames;
    leaves = [ "busybox-w32-${version}.tgz" ] ++ crtSources;
    copied = [
      "compat"
      "gen_build_files.c"
      "usage_compressed.c"
    ];
    texts = [
      "BB_VER.h"
      "advapi32.def"
      "busybox-w32-edits.sha256"
      "common_bufsiz.h"
      "embedded_scripts.h"
      "kernel32.def"
      "write-text.kaem"
    ];
  }
  // {
    "busybox-w32's script runs tinycc-native with the headers its library script names" = {
      expr = map (drv: [ drv.name (g.variable "C_INCLUDE_PATH" drv) ]) (
        builtins.filter (
          drv:
          let
            text = g.scriptOf drv;
          in
          text != null && g.hasInfix "/bin/tcc.exe " text
        ) added
      );
      expected = [
        [
          "busybox-w32-${version}"
          (g.variable "C_INCLUDE_PATH" (g.derivationOf "pkgs.tinycc-native.libs"))
        ]
      ];
    };

    # One per busybox-w32 source, the empty MINGW_VER Makefile.flags defines.
    "no C string literal busybox-w32's script passes names a store path" = {
      expr =
        let
          strings = builtins.concatMap g.cStrings (g.scriptsOf added);
        in
        [
          (builtins.length strings)
          (builtins.filter (text: g.hasInfix "\${NIX_STORE}" text) strings)
        ];
      expected = [
        sourceCount
        [ ]
      ];
    };

    "every file busybox-w32's edits write is checked against its sum, once they are all made" = {
      expr = {
        inherit edited summed;
        sumsAreTheBuilds =
          builtins.filter (file: g.sourceName file == "busybox-w32-edits.sha256") (
            builtins.concatMap (drv: drv.inputs.srcs) added
          ) == [ (g.textSource "busybox-w32-edits.sha256" sums) ];
        oneCheckAfterTheEdits = builtins.length checks == 1 && builtins.all (index: index < builtins.head checks) replaces;
      };
      expected = {
        inherit edited;
        summed = edited;
        sumsAreTheBuilds = true;
        oneCheckAfterTheEdits = true;
      };
    };
  }
)
