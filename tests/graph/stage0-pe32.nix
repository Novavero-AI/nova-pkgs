# The stage0-pe32 chain, read back as the build driver reads it: every
# derivation reachable from the seed, the ten links and mescc-tools-extra's
# thirteen programs.  The chain is full-source only if nothing reaches it but
# the seed and the sources, so the graph's leaves are exactly those six
# fetches, no derivation takes a plain input source, and each of the thirty
# commands of stage0-pe32's x86/mescc-tools-mini.cmd, and each of the five
# steps of every mescc-tools-extra program, is a step run by a program the
# graph builds.  Every program built from C, hex2-new and kaem included, is
# those five steps with the arguments the .cmd gives kaem.  hex0 carries the
# seed's hash as its own, so the build itself checks that the seed reproduces
# itself.
#
# The bin directories and tests/ladder/run-command.nix's writeText and
# runCommand builds add derivations kaem builds and no leaf, and read nothing
# but the scripts evaluation writes.  Each bin directory's script copies the
# programs its variables name to bin/<name>.exe, runCommand runs its script
# from those directories on a PATH joined with ;, and a store path in that
# script is spelled from NIX_STORE.
#
# Across the whole package set, a derivation that the seed, a link, a
# mescc-tools-extra program or kaem builds asks to build outside the sandbox
# with __noChroot, since none of them loads at any base but its own, and no
# other derivation asks it.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  links = [
    "hex0"
    "hex1"
    "hex2"
    "catm"
    "M0"
    "cc_x86"
    "M2"
    "M1"
    "hex2-new"
    "kaem-unwrapped"
  ];
  extras = [
    "sha256sum"
    "match"
    "mkdir"
    "untar"
    "ungz"
    "unbz2"
    "unxz"
    "catm"
    "cp"
    "chmod"
    "rm"
    "replace"
    "wrap"
  ];
  bins = [
    "kaem"
    "mescc-tools"
    "mescc-tools-extra"
  ];
  runs = [
    "hello"
    "copies"
    "fails"
    "marks"
  ];

  stageKey = name: "pkgs.stage0-pe32.${name}";
  extraKey = name: "pkgs.stage0-pe32.mescc-tools-extra.${name}";
  runKey = name: "run-command.${name}";

  chainRoots = map stageKey ([ "seed" ] ++ links) ++ map extraKey extras;
  fullRoots = chainRoots ++ map stageKey bins ++ map runKey runs;

  chain = g.needed chainRoots;
  full = g.needed fullRoots;

  # The derivations the bin directories and run-command.nix add.
  added = g.addedBy chainRoots fullRoots;

  nameOf = drv: drv.name;
  outOf = drv: drv.env.out;
  isUnpack = drv: drv.builder == "builtin:unpack";
  isStep = drv: !(g.isFetch drv) && !(isUnpack drv);
  steps = builtins.filter isStep chain;
  unpacks = builtins.filter isUnpack chain;
  fetches = builtins.filter g.isFetch chain;

  # The names of the inputs of a derivation that make the program it runs.
  builderNamesOf =
    drv: map nameOf (builtins.filter (input: outOf input == drv.builder) (g.inputsOf drv));

  builtBy = key: g.derivationOf key;
  outText = key: outOf (builtBy key);

  # A program's steps, last first: each step after the compile has one
  # input that is a step and not the program it runs.
  stepsBack =
    drv:
    let
      before = builtins.filter (input: isStep input && outOf input != drv.builder) (g.inputsOf drv);
    in
    [ drv ] ++ (if before == [ ] then [ ] else stepsBack (builtins.head before));

  # A file in an unpacked repository, as <repo>/<path>, where the path
  # begins with the unpack's output and the directory the archive holds.
  inRepository =
    arg: unpack:
    let
      root = "${outOf unpack}/";
      repo = builtins.head (builtins.match "(.*)-[^-]*" (nameOf unpack));
      inside = builtins.match "[^/]*/(.*)" (builtins.substring (builtins.stringLength root) (-1) arg);
    in
    if g.hasPrefix root arg && inside != null then [ "${repo}/${builtins.head inside}" ] else [ ];

  # An argument as the .cmd spells it: the step's own output, which the .drv
  # holds as its placeholder until the build, as $out, another step's output
  # by that step's name, and a file in an unpacked repository as
  # <repo>/<path>.
  spell =
    drv: arg:
    let
      found =
        map nameOf (builtins.filter (input: outOf input == arg) (g.inputsOf drv))
        ++ builtins.concatMap (inRepository arg) unpacks;
    in
    if arg == builtins.placeholder "out" then
      "$out"
    else if found == [ ] then
      arg
    else
      builtins.head found;

  command = drv: [
    (nameOf drv)
    (builderNamesOf drv)
    (map (spell drv) drv.args)
  ];

  # Each variable of a bin directory that names a program, with the name of
  # the program's derivation.
  installs =
    drv:
    g.normalised (
      builtins.concatMap (
        var:
        map (input: [
          var
          (nameOf input)
        ]) (builtins.filter (input: outOf input == drv.env.${var}) (g.inputsOf drv))
      ) (builtins.filter (var: var != "builder") (builtins.attrNames drv.env))
    );

  runsWith = drv: [
    drv.builder
    (map (spell drv) drv.args)
    (g.variable "PATH" drv)
  ];

  scriptOf =
    drv:
    let
      found = builtins.filter (input: nameOf input == "${nameOf drv}-builder") (g.inputsOf drv);
    in
    if found == [ ] then null else builtins.head found;

  textFile = drv: [
    drv.builder
    (g.variable "PATH" drv)
    (g.variable "passAsFile" drv)
    (g.variable "text" drv)
    (g.sorted (map nameOf (g.inputsOf drv)))
  ];

  # The outputs of every program here: the seed, the links and the bin
  # directories, which build every derivation of the chain and every one
  # kaem runs, and mescc-tools-extra's programs, so a derivation that runs
  # one of those as its builder is held to the same rule.  runsLink is
  # whether a derivation's builder is one of them.
  linkOutputs =
    map (name: outText (stageKey name)) ([ "seed" ] ++ links ++ bins)
    ++ map (name: outText (extraKey name)) extras;
  runsLink =
    drv: builtins.any (output: drv.builder == output || g.hasPrefix "${output}/" drv.builder) linkOutputs;
  outsideSandbox = drv: (drv.env.__noChroot or null) == "1";
  everything = builtins.attrValues g.derivations;

  kaemExe = "${outText (stageKey "kaem")}/bin/kaem.exe";
  extraPath = "${outText (stageKey "mescc-tools-extra")}/bin";
  nixStore = "\${NIX_STORE}";
  hello = "${nixStore}/${builtins.baseNameOf (outText (runKey "hello"))}";

  # The script kaem runs to lay out a bin directory of the programs named.
  installScript =
    names:
    builtins.concatStringsSep "" (
      map (line: line + "\n") (
        [ "\${mkdir} -p \${out}/bin" ]
        ++ builtins.concatMap (name: [
          "\${cp} \${${name}} \${out}/bin/${name}.exe"
          "\${chmod} 555 \${out}/bin/${name}.exe"
        ]) (g.sorted names)
      )
    );

  # The script writeText's derivation and every runCommand's copy the text
  # with.
  writeTextFile = g.textSource "write-text.kaem" "cp \${textPath} \${out}\n";

  fetchNames = [
    "M2-Planet-ee0bf91.tar.gz"
    "M2libc-2b273e8.tar.gz"
    "hex0-seed.exe"
    "mescc-tools-6b24c95.tar.gz"
    "mescc-tools-extra-c0f1815.tar.gz"
    "stage0-pe32-bf8befe.tar.gz"
  ];

  # The steps that build a C program on M2libc's POSIX layer, named for
  # stem: the file each writes, the program it runs and its arguments.
  cProgram =
    executable: stem: files: [
      [
        "${stem}.M1"
        [ "M2.exe" ]
        (
          [
            "--architecture"
            "x86"
            "-D"
            "__windows__=1"
          ]
          ++ builtins.concatMap (file: [
            "-f"
            file
          ]) files
          ++ [
            "-o"
            "$out"
          ]
        )
      ]
      [
        "${stem}-0.M1"
        [ "catm.exe" ]
        [
          "$out"
          "M2libc/x86/x86_defs.M1"
          "M2libc/x86/windows/libc-core.M1"
          "M2libc/x86/windows/libc-full.M1"
          "${stem}.M1"
          "M2libc/x86/windows/pe-end-shim.M1"
        ]
      ]
      [
        "${stem}.hex2"
        [ "M0.exe" ]
        [
          "${stem}-0.M1"
          "$out"
        ]
      ]
      [
        "${stem}-0.hex2"
        [ "catm.exe" ]
        [
          "$out"
          "M2libc/x86/windows/PE32-i386.hex2"
          "M2libc/x86/windows/ntdll-i386.hex2"
          "${stem}.hex2"
        ]
      ]
      [
        executable
        [ "hex2.exe" ]
        [
          "${stem}-0.hex2"
          "$out"
        ]
      ]
    ];

  # Phase-7's M2libc files, which are what <stdio.h> reaches on the
  # x86/windows target and bootstrappable.c, and Phase-8's, which add the
  # string.c that <string.h> reaches.  catm is the one program here that
  # does not include <string.h>.
  libcBelowString = [
    "sys/types.h"
    "stddef.h"
    "sys/utsname.h"
    "x86/windows/utf8.c"
    "x86/windows/ntdll.c"
    "x86/windows/unistd.c"
    "x86/windows/process.c"
    "x86/windows/fcntl.c"
    "fcntl.c"
    "x86/windows/sys/stat.c"
    "ctype.c"
    "stdlib.c"
  ];
  libcAboveString = [
    "stdarg.h"
    "stdio.h"
    "stdio.c"
    "bootstrappable.c"
  ];
  libcPosix = map (file: "M2libc/${file}") (libcBelowString ++ libcAboveString);
  libcString = map (file: "M2libc/${file}") (libcBelowString ++ [ "string.c" ] ++ libcAboveString);

  # The .cmd's two programs built from C and mescc-tools-extra's, by
  # attribute, with the steps that build each.
  cmdPrograms = [
    [
      "hex2-new"
      (cProgram "hex2-new.exe" "hex2_linker" (
        libcPosix
        ++ map (file: "mescc-tools/${file}") [
          "hex2.h"
          "hex2_linker.c"
          "hex2_word.c"
          "hex2.c"
        ]
      ))
    ]
    [
      "kaem-unwrapped"
      (cProgram "kaem.exe" "kaem" (
        libcString
        ++ map (file: "mescc-tools/Kaem/${file}") [
          "kaem.h"
          "variable.c"
          "kaem_globals.c"
          "kaem.c"
        ]
      ))
    ]
  ];
  extraPrograms = map (name: [
    "mescc-tools-extra.${name}"
    (cProgram "${name}.exe" name (
      (if name == "catm" then libcPosix else libcString) ++ [ "mescc-tools-extra/${name}.c" ]
    ))
  ]) extras;

  # Each command of the .cmd: the file it writes and the program it runs.
  commands = [
    [ "hex0.exe" "hex0-seed.exe" ]
    [ "hex1.exe" "hex0.exe" ]
    [ "hex2.exe" "hex1.exe" ]
    [ "catm.exe" "hex2.exe" ]
    [ "M0.hex2" "catm.exe" ]
    [ "M0.exe" "hex2.exe" ]
    [ "cc_x86-0.hex2" "M0.exe" ]
    [ "cc_x86.hex2" "catm.exe" ]
    [ "cc_x86.exe" "hex2.exe" ]
    [ "M2-0.c" "catm.exe" ]
    [ "M2-0.M1" "cc_x86.exe" ]
    [ "M2-0-0.M1" "catm.exe" ]
    [ "M2-0.hex2" "M0.exe" ]
    [ "M2-0-0.hex2" "catm.exe" ]
    [ "M2.exe" "hex2.exe" ]
    [ "M1-macro.M1" "M2.exe" ]
    [ "M1-macro-0.M1" "catm.exe" ]
    [ "M1-macro.hex2" "M0.exe" ]
    [ "M1-macro-0.hex2" "catm.exe" ]
    [ "M1.exe" "hex2.exe" ]
    [ "hex2_linker.M1" "M2.exe" ]
    [ "hex2_linker-0.M1" "catm.exe" ]
    [ "hex2_linker.hex2" "M0.exe" ]
    [ "hex2_linker-0.hex2" "catm.exe" ]
    [ "hex2-new.exe" "hex2.exe" ]
    [ "kaem.M1" "M2.exe" ]
    [ "kaem-0.M1" "catm.exe" ]
    [ "kaem.hex2" "M0.exe" ]
    [ "kaem-0.hex2" "catm.exe" ]
    [ "kaem.exe" "hex2.exe" ]
  ];

  reverse =
    list:
    builtins.genList (index: builtins.elemAt list (builtins.length list - 1 - index)) (
      builtins.length list
    );

  # A program of cmdPrograms or extraPrograms by attribute, with the steps
  # that build it as the graph holds them.
  stepsOfProgram =
    program:
    let
      attr = builtins.elemAt program 0;
    in
    [
      attr
      (map command (reverse (stepsBack (builtBy (stageKey attr)))))
    ];

  # The file each step of an extraPrograms program writes, and the program
  # it runs.
  extraRuns = builtins.concatMap (
    program:
    map (step: [
      (builtins.elemAt step 0)
      (builtins.elemAt step 1)
    ]) (builtins.elemAt program 1)
  ) extraPrograms;

  fullLeaves = builtins.filter g.isLeaf full;
in
runTests {
  "the chain instantiates: ninety-five steps, five unpacks and six fetches" = {
    expr = [
      (builtins.length steps)
      (builtins.length unpacks)
      (builtins.length fetches)
    ];
    expected = [
      95
      5
      6
    ];
  };

  "no derivation of the chain takes a plain input source" = {
    expr = map nameOf (builtins.filter (drv: drv.inputs.srcs != [ ]) chain);
    expected = [ ];
  };

  "the chain's leaves are the seed and the five source archives, all fixed-output" = {
    expr = g.leavesOf chain;
    expected = {
      names = g.sorted fetchNames;
      allFixedFetches = true;
    };
  };

  "each source archive is unpacked from its fetch alone" = {
    expr = map (drv: map (input: input.builder) (g.inputsOf drv)) unpacks;
    expected = builtins.genList (_: [ "builtin:fetchurl" ]) 5;
  };

  "every step is an i686-windows derivation" = {
    expr = map nameOf (builtins.filter (drv: drv.system != "i686-windows") steps);
    expected = [ ];
  };

  "each step is run by an input, the program its command runs" = {
    expr = g.normalised (map (drv: [ (nameOf drv) (builderNamesOf drv) ]) steps);
    expected = g.normalised (
      map (pair: [ (builtins.elemAt pair 0) [ (builtins.elemAt pair 1) ] ]) commands
      ++ extraRuns
    );
  };

  "each program built from C is the five steps that build kaem, with their arguments" = {
    expr = map stepsOfProgram (cmdPrograms ++ extraPrograms);
    expected = cmdPrograms ++ extraPrograms;
  };

  "hex0 is fixed-output to the seed's own hash" = {
    expr = (builtBy (stageKey "hex0")).outputs.out;
    expected = (builtBy (stageKey "seed")).outputs.out;
  };

  "the bin directories and run-command.nix add ten derivations" = {
    expr = g.namesOf added;
    expected = g.sorted [
      "kaem"
      "mescc-tools"
      "mescc-tools-extra"
      "hello.txt"
      "run-command-copies"
      "run-command-copies-builder"
      "run-command-fails"
      "run-command-fails-builder"
      "run-command-marks"
      "run-command-marks-builder"
    ];
  };

  "with them the leaves are still the seed and the five source archives" = {
    expr = g.namesOf fullLeaves;
    expected = g.sorted fetchNames;
  };

  # Each of these is the source a derivation reads from a script that
  # evaluation writes with builtins.toFile, so each is checked by the path
  # its text makes.
  "they read no input source but the scripts evaluation writes as text" = {
    expr = g.normalised (
      map (drv: [
        (nameOf drv)
        drv.inputs.srcs
      ]) (builtins.filter (drv: drv.inputs.srcs != [ ]) added)
    );
    expected = g.normalised [
      [ "hello.txt" [ writeTextFile ] ]
      [ "kaem" [ (g.textSource "kaem-bin.kaem" (installScript [ "kaem" ])) ] ]
      [ "mescc-tools" [ (g.textSource "mescc-tools-bin.kaem" (installScript [ "M1" "M2-Planet" "hex2" ])) ] ]
      [ "mescc-tools-extra" [ (g.textSource "mescc-tools-extra-bin.kaem" (installScript extras)) ] ]
      [ "run-command-copies-builder" [ writeTextFile ] ]
      [ "run-command-fails-builder" [ writeTextFile ] ]
      [ "run-command-marks-builder" [ writeTextFile ] ]
    ];
  };

  "every derivation they add is i686-windows" = {
    expr = map nameOf (builtins.filter (drv: drv.system != "i686-windows") added);
    expected = [ ];
  };

  "kaem lays out each bin directory from the programs its variables name" = {
    expr = map (key: [
      key
      (builderNamesOf (builtBy (stageKey key)))
      (installs (builtBy (stageKey key)))
    ]) bins;
    expected = [
      [ "kaem" [ "kaem.exe" ] (g.normalised [ [ "chmod" "chmod.exe" ] [ "cp" "cp.exe" ] [ "kaem" "kaem.exe" ] [ "mkdir" "mkdir.exe" ] ]) ]
      [ "mescc-tools" [ "kaem.exe" ] (g.normalised [ [ "M1" "M1.exe" ] [ "M2-Planet" "M2.exe" ] [ "chmod" "chmod.exe" ] [ "cp" "cp.exe" ] [ "hex2" "hex2-new.exe" ] [ "mkdir" "mkdir.exe" ] ]) ]
      [ "mescc-tools-extra" [ "kaem.exe" ] (g.normalised (map (name: [ name "${name}.exe" ]) extras)) ]
    ];
  };

  "each bin directory's script copies its programs to bin/<name>.exe and chmods each 555, and writeText's copies the text" = {
    expr = map (key: (builtBy key).inputs.srcs) (map stageKey bins ++ [ (runKey "hello") ]);
    expected = [
      [ (g.textSource "kaem-bin.kaem" (installScript [ "kaem" ])) ]
      [ (g.textSource "mescc-tools-bin.kaem" (installScript [ "M1" "M2-Planet" "hex2" ])) ]
      [ (g.textSource "mescc-tools-extra-bin.kaem" (installScript extras)) ]
      [ writeTextFile ]
    ];
  };

  "runCommand runs its script with kaem from the bin directories, on PATH joined with ';'" = {
    expr = map (name: runsWith (builtBy (runKey name))) [ "copies" "fails" "marks" ];
    expected = map (name: [
      kaemExe
      [ "--verbose" "--strict" "--file" "run-command-${name}-builder" ]
      (builtins.concatStringsSep ";" (map (attr: "${outText (stageKey attr)}/bin") bins))
    ]) [ "copies" "fails" "marks" ];
  };

  "marks is fixed-output to the NAR hash of its tree with bin/hello executable" = {
    expr = {
      inherit (builtBy (runKey "marks")) outputs;
      hash = (builtBy (runKey "marks")).env.outputHash;
    };
    expected = {
      outputs.out = {
        hash = "sha256-17JBKjL0/0vpNA5rvTPjFsZP3zhiO6TnbtivVw367po=";
        method = "nar";
      };
      hash = "d7b2412a32f4ff4be9340e6bbd33e316c64fdf38623ba4e76ed8af570dfaee9a";
    };
  };

  "every derivation the seed, a link, a mescc-tools-extra program or kaem builds sets __noChroot, and no other does" = {
    expr = {
      chainAndAdded = builtins.all runsLink (steps ++ added);
      inside = g.namesOf (builtins.filter (drv: runsLink drv && !(outsideSandbox drv)) everything);
      outside = g.namesOf (builtins.filter (drv: outsideSandbox drv && !(runsLink drv)) everything);
    };
    expected = {
      chainAndAdded = true;
      inside = [ ];
      outside = [ ];
    };
  };

  "writeText passes its text as a file, and runCommand's script spells a store path from NIX_STORE" = {
    expr = map textFile [
      (builtBy (runKey "hello"))
      (scriptOf (builtBy (runKey "copies")))
    ];
    expected = [
      [ kaemExe extraPath "text" "stage0-pe32 runs a kaem script\n" [ "kaem" "mescc-tools-extra" ] ]
      [
        kaemExe
        extraPath
        "text"
        "mkdir -p \${out}/a/b\ncp ${hello} \${out}/a/b/hello.txt\ncatm \${out}/twice.txt ${hello} ${hello}\n"
        [ "hello.txt" "kaem" "mescc-tools-extra" ]
      ]
    ];
  };
}
