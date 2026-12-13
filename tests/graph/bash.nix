# bash, read back as the build driver reads it: what it and
# tests/ladder/bash.nix's checks add to the closure of the package set's
# stdenv.  The leaves it adds are bash's tarball, GNU's twenty official
# patches and nixpkgs' setup.sh, each fetched fixed-output.  A derivation runs
# busybox's awk over the patches with context-to-unified.awk, and bash applies
# its output, one patch for each in order, then win32.patch.  A second
# derivation extracts the files of glibc's regex from the release archive
# busybox-w32 is built from, which adds no leaf, and bash compiles them into
# the port's library, where configure finds regcomp and regexec.  bash is
# configured without job control, line editing, history, translations or
# network redirections, with its own malloc and the cache answers the port
# gives configure, and is linked with the port's main at a fixed image base,
# which its copies of itself need.
# The checks run bash itself as the builder, with probe, which the stdenv
# builds and which holds fork-probe too, and a #! script whose interpreter is
# bash.  setupSh is a package whose builder is bash too, sourcing the setup.sh
# of nixpkgs' generic stdenv, fetched from a fixed revision, through a stdenv
# derivation that has bash as its shell.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  stdenvRoot = "pkgs.stdenv.cc";
  bashRoot = "pkgs.bash";
  checksRoot = "bash.checks";
  scriptsRoot = "bash.scripts";
  setupShRoot = "bash.setupSh";
  appletsRoot = "pkgs.seedStdenv.applets";
  gnumakeRoot = "pkgs.gnumake";
  roots = [
    stdenvRoot
    bashRoot
    checksRoot
    scriptsRoot
    setupShRoot
  ];

  # The revision of nixpkgs whose setup.sh the stdenv sources, and the
  # SHA-256 of that file.
  nixpkgsRevision = "5eb598da22ce76bc18ec85ecc1de66ca838b3514";
  setupScriptHash = "6d4bedeeb9a40cca94eed15bea2ce3ab77f65908470c62b62399ba9b04ac02ab";

  # The numbers of GNU's official patches, as their file names spell them.
  patchNumbers = builtins.genList (
    index:
    let
      number = index + 1;
    in
    if number < 10 then "00${toString number}" else "0${toString number}"
  ) 20;

  configureFlags = [
    "--disable-job-control"
    "--disable-readline"
    "--disable-history"
    "--disable-nls"
    "--disable-net-redirections"
    "--without-curses"
    "--with-bash-malloc"
    "bash_cv_dev_fd=standard"
    "bash_cv_dev_stdin=present"
    "bash_cv_getcwd_malloc=yes"
    "bash_cv_getenv_redef=no"
    "ac_cv_func_strdup=no"
    "ac_cv_func_wcsdup=no"
    "ac_cv_sys_interpreter=no"
  ];

  added = g.addedBy [ stdenvRoot ] roots;
  bash = g.derivationOf bashRoot;
  checks = g.derivationOf checksRoot;
  scripts = g.derivationOf scriptsRoot;
  setupSh = g.derivationOf setupShRoot;

  # The derivation of the rung with a name, or null where it has none.
  named =
    name:
    let
      found = builtins.filter (drv: drv.name == name) added;
    in
    if found == [ ] then null else builtins.head found;
  unified = named "bash-5.3-patches";
  regex = named "bash-5.3-regex";
  probe = named "bash-probe";
  fetchedPatches = map (number: named "bash53-${number}") patchNumbers;

  # busybox-w32 and the release archive it is built from, which the regex
  # derivation reads and the stdenv's builder already needs.
  busybox = g.derivationOf "pkgs.busybox-w32";
  archives = map (drv: drv.env.out) (
    builtins.filter (drv: g.isFetch drv && g.hasPrefix "busybox-w32-" drv.name) (
      g.needed [ "pkgs.busybox-w32" ]
    )
  );

  # The files of the archive's win32/ directory that make the regex.
  regexMembers = map (file: "busybox-w32/win32/${file}") [
    "actype.h"
    "regcomp.c"
    "regex.c"
    "regex.h"
    "regex_internal.c"
    "regex_internal.h"
    "regexec.c"
  ];

  setupStdenv = named "setup-sh-stdenv";
  setupScript = named "setup.sh";

  # An argument as a test compares it: the name of a file of this
  # repository a derivation reads, and any other argument as it is.
  argumentName =
    argument:
    if g.hasPrefix "${g.storeDir}/" argument then g.sourceName (builtins.baseNameOf argument) else argument;
in
runTests {
  "derivations added" = {
    expr = g.namesOf added;
    expected = g.sorted (
      [
        "bash-5.3p20"
        "bash-5.3-patches"
        "bash-5.3-regex"
        "bash-5.3.tar.gz"
        "bash-probe"
        "bash-scripts"
        "bash-checks"
        "setup-sh-stdenv"
        "setup-sh-hello"
        "setup.sh"
      ]
      ++ map (number: "bash53-${number}") patchNumbers
    );
  };

  "the leaves it adds are bash's tarball, GNU's official patches and nixpkgs' setup.sh, each fetched fixed-output" = {
    expr = g.leavesOf added;
    expected = {
      names = g.sorted (
        [
          "bash-5.3.tar.gz"
          "setup.sh"
        ]
        ++ map (number: "bash53-${number}") patchNumbers
      );
      allFixedFetches = true;
    };
  };

  "busybox's awk writes each official patch, in order, as a unified diff" = {
    expr = [
      (g.wordsOf "patches" unified)
      (builtins.filter (name: name == "context-to-unified.awk") (map g.sourceName unified.inputs.srcs))
    ];
    expected = [
      (map (drv: drv.env.out) fetchedPatches)
      [ "context-to-unified.awk" ]
    ];
  };

  "bash applies the unified official patches in order, then win32.patch" = {
    expr =
      let
        patches = g.wordsOf "patches" bash;
        count = builtins.length patchNumbers;
      in
      [
        (g.take count patches)
        (map (path: g.sourceName (builtins.baseNameOf path)) (g.take 1 (g.drop count patches)))
      ];
    expected = [
      (map (number: "${unified.env.out}/bash53-${number}.patch") patchNumbers)
      [ "win32.patch" ]
    ];
  };

  "busybox's tar takes the files of glibc's regex by name from the archive busybox-w32 is built from, and the derivation reads nothing else" = {
    expr = [
      regex.builder
      [ (g.variable "archive" regex) ]
      (g.wordsOf "members" regex)
      (map g.sourceName regex.inputs.srcs)
      (g.sorted (map (drv: drv.env.out) (g.inputsOf regex)))
    ];
    expected = [
      "${busybox.env.out}/bin/busybox.exe"
      archives
      regexMembers
      [ "bash-regex.sh" ]
      (g.sorted ([ busybox.env.out ] ++ archives))
    ];
  };

  "bash takes the regex's files as an input" = {
    expr = g.variable "regex" bash;
    expected = regex.env.out;
  };

  "bash is configured as a builder's shell, with the port's cache answers" = {
    expr = g.wordsOf "configureFlags" bash;
    expected = configureFlags;
  };

  "bash links the port's main, at a fixed image base" = {
    expr = g.wordsOf "makeFlags" bash;
    expected = [
      "LOCAL_LIBS=win32/main.o"
      "ADDON_LDFLAGS=-Wl,--disable-dynamicbase"
    ];
  };

  "the checks run bash itself as the builder, with probe, GNU make and the #! scripts, whose interpreters are bash and probe" = {
    expr = [
      checks.builder
      (builtins.filter (name: name == "checks.sh") (
        map (path: g.sourceName (builtins.baseNameOf path)) (
          builtins.filter (g.hasPrefix "${g.storeDir}/") checks.args
        )
      ))
      (g.variable "probe" checks)
      (g.variable "scripts" checks)
      (g.variable "make" checks)
      (g.variable "interpreter" scripts)
      (g.variable "relayInterpreter" scripts)
    ];
    expected = [
      "${bash.env.out}/bin/bash.exe"
      [ "checks.sh" ]
      probe.env.out
      scripts.env.out
      "${g.outputOf gnumakeRoot}/bin/make.exe"
      "${bash.env.out}/bin/bash"
      "${probe.env.out}/bin/probe"
    ];
  };

  "setup.sh is nixpkgs' generic stdenv's, at one revision, fixed-output by its SHA-256" = {
    expr = [
      (g.variable "url" setupScript)
      (g.variable "outputHash" setupScript)
    ];
    expected = [
      "https://raw.githubusercontent.com/NixOS/nixpkgs/${nixpkgsRevision}/pkgs/stdenv/generic/setup.sh"
      setupScriptHash
    ];
  };

  "the stdenv's builder is bash, which is its shell, with busybox's applets and GNU make on PATH, a setup hook and the compiler as inputs, and setup.sh" = {
    expr =
      let
        inputs = g.wordsOf "defaultNativeBuildInputs" setupStdenv;
      in
      [
        setupStdenv.builder
        (map argumentName setupStdenv.args)
        (g.variable "shell" setupStdenv)
        (g.wordsOf "initialPath" setupStdenv)
        (map argumentName (g.take 1 inputs))
        (g.drop 1 inputs)
        (g.variable "defaultBuildInputs" setupStdenv)
        (g.variable "setup" setupStdenv)
      ];
    expected = [
      "${bash.env.out}/bin/bash.exe"
      [
        "-e"
        "stdenv-builder.sh"
      ]
      "${bash.env.out}/bin/bash.exe"
      [
        (g.outputOf appletsRoot)
        (g.outputOf gnumakeRoot)
      ]
      [ "record-phases.sh" ]
      [ (g.outputOf stdenvRoot) ]
      ""
      setupScript.env.out
    ];
  };

  "the package's builder is bash, which sources the stdenv's setup and then the package's builder script, and its makefile gets the output as PREFIX" = {
    expr = [
      setupSh.builder
      (map argumentName setupSh.args)
      (g.variable "stdenv" setupSh)
      (g.variable "makeFlags" setupSh)
      (g.variable "doCheck" setupSh)
      (g.variable "CC" setupSh)
      (g.copiedSources [ setupSh ])
    ];
    expected = [
      "${bash.env.out}/bin/bash.exe"
      [
        "-e"
        "source-stdenv.sh"
        "package-builder.sh"
      ]
      setupStdenv.env.out
      "PREFIX=$(out)"
      "1"
      "gcc"
      [
        "hello"
        "package-builder.sh"
        "source-stdenv.sh"
      ]
    ];
  };
}
