# bash, read back as the build driver reads it: what it and
# tests/ladder/bash.nix's checks add to the closure of the package set's
# stdenv.  The leaves it adds are bash's tarball and GNU's twenty official
# patches, each fetched fixed-output.  A derivation runs busybox's awk over
# the patches with context-to-unified.awk, and bash applies its output, one
# patch for each in order, then win32.patch.  bash is configured without job
# control, line editing, history, translations or network redirections, with
# its own malloc and the cache answers the port gives configure, and is linked
# with the port's main at a fixed image base, which its copies of itself need.
# The checks run bash itself as the builder, with probe, which the stdenv
# builds and which holds fork-probe too, and a #! script whose interpreter is
# bash.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  stdenvRoot = "pkgs.stdenv.cc";
  bashRoot = "pkgs.bash";
  checksRoot = "bash.checks";
  scriptsRoot = "bash.scripts";
  roots = [
    stdenvRoot
    bashRoot
    checksRoot
    scriptsRoot
  ];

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

  # The derivation of the rung with a name, or null where it has none.
  named =
    name:
    let
      found = builtins.filter (drv: drv.name == name) added;
    in
    if found == [ ] then null else builtins.head found;
  unified = named "bash-5.3-patches";
  probe = named "bash-probe";
  fetchedPatches = map (number: named "bash53-${number}") patchNumbers;
in
runTests {
  "derivations added" = {
    expr = g.namesOf added;
    expected = g.sorted (
      [
        "bash-5.3p20"
        "bash-5.3-patches"
        "bash-5.3.tar.gz"
        "bash-probe"
        "bash-scripts"
        "bash-checks"
      ]
      ++ map (number: "bash53-${number}") patchNumbers
    );
  };

  "the leaves it adds are bash's tarball and GNU's official patches, each fetched fixed-output" = {
    expr = g.leavesOf added;
    expected = {
      names = g.sorted ([ "bash-5.3.tar.gz" ] ++ map (number: "bash53-${number}") patchNumbers);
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

  "the checks run bash itself as the builder, with probe and the #! scripts, whose interpreters are bash and probe" = {
    expr = [
      checks.builder
      (builtins.filter (name: name == "checks.sh") (
        map (path: g.sourceName (builtins.baseNameOf path)) (
          builtins.filter (g.hasPrefix "${g.storeDir}/") checks.args
        )
      ))
      (g.variable "probe" checks)
      (g.variable "scripts" checks)
      (g.variable "interpreter" scripts)
      (g.variable "relayInterpreter" scripts)
    ];
    expected = [
      "${bash.env.out}/bin/bash.exe"
      [ "checks.sh" ]
      probe.env.out
      scripts.env.out
      "${bash.env.out}/bin/bash"
      "${probe.env.out}/bin/probe"
    ];
  };
}
