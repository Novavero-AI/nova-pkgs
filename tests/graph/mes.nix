# Mes, read back as the build driver reads it: what its source tree,
# libraries, compiler and C library sources, and tests/ladder/mes.nix's
# checks, add to the closure of the stage0 tools they run on.  The rung is
# full-source only if the leaves it adds are the Mes and NYACC archives and
# it reads no input source but the scripts evaluation writes.  The builder
# spells a store path with a backslash, which starts an escape in a C or
# Scheme string, so no script writes a path into Mes's source with replace,
# and every script that runs Mes sets the paths and sizes it reads in its
# environment instead.  exec-bit is fixed-output to the NAR hash of the
# files its program makes, with the execute bits their modes set.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  tools = map (name: "pkgs.stage0-pe32.${name}") [
    "kaem"
    "mescc-tools"
    "mescc-tools-extra"
  ];
  mesRoots = map (name: "pkgs.mes.${name}") [
    "nyacc"
    "srcPost"
    "libs"
    "compiler"
    "libc"
  ];
  checks = map (name: "mes.${name}") [
    "mes-m2"
    "mes"
    "hello"
    "exec-bit"
  ];
  roots = tools ++ mesRoots ++ checks;

  added = g.addedBy tools roots;
  prefix = (import ../.. { }).mes.srcPrefix;
  outText = key: g.outputOf key;

  mesRunners = [
    "mes-crt1-0.28"
    "mes-libc-mini-0.28"
    "mes-libmescc-0.28"
    "mes-libc-0.28"
    "mes-libc+tcc-0.28"
    "mes-0.28"
    "mes-m2-get-version"
    "mes-get-version"
    "mes-hello"
    "mes-exec-bit"
  ];

  # Each kaem.runCommand adds its script, written by writeText as
  # <name>-builder; mes-libc-0.28 is both the libc MesCC compiles and the
  # sources for TinyCC, as in nixpkgs.
  addedNames =
    [
      "mes-77ff40b.tar.gz"
      "nyacc-1.09.1.tar.gz"
      "hello.c"
      "exec-bit.c"
    ]
    ++ builtins.concatMap
      (name: [
        name
        "${name}-builder"
      ])
      (
        mesRunners
        ++ [
          "nyacc-1.09.1"
          "mes-src-0.28"
          "mes-m2-libs-0.28"
          "mes-libc-0.28"
        ]
      );

  quote = dir: "\"${dir}\"";
  mesEnv = [
    [ "MES_ARENA" "20000000" ]
    [ "MES_STACK" "60000" ]
    [ "MES_PREFIX" prefix ]
    [
      "GUILE_LOAD_PATH"
      (builtins.concatStringsSep ":" (
        map quote [
          "${prefix}/mes/module"
          "${prefix}/module"
          "${outText "pkgs.mes.nyacc"}/share/nyacc-1.09.1/module"
        ]
      ))
    ]
    [ "M1" "${outText "pkgs.stage0-pe32.mescc-tools"}/bin/M1.exe" ]
    [ "HEX2" "${outText "pkgs.stage0-pe32.mescc-tools"}/bin/hex2.exe" ]
  ];

  runsMes =
    script: g.hasInfix "/bin/mes-m2.exe " script || g.hasInfix "/bin/mes.exe " script;
  runners = builtins.filter (drv: let script = g.scriptOf drv; in script != null && runsMes script) added;

  # What each replace line of a script writes into the file it edits.
  replacements =
    script:
    builtins.concatMap (
      line:
      let
        stripped = g.strip line;
        found = builtins.match ".*(--replace-with.*)" stripped;
      in
      if g.hasPrefix "replace " stripped then [ (if found == null then "" else builtins.head found) ] else [ ]
    ) (g.lines script);
  written = builtins.concatMap replacements (g.scriptsOf added);

  # What tests/ladder/mes.nix's exec-bit program makes: three files holding
  # one line, the one open creates with mode 0755 and the one chmod gives
  # 0755 executable, the one open creates with 0644 not.  The NAR hash of
  # that tree, which nix-hash --type sha256 prints for it.
  execBitHash = "fb6574a2340a74fd8557859e349750994d8e04f3cb0c0f3c4f042ce350790815";
in
runTests (
  g.rung {
    before = tools;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the two fetches is i686-windows";
      leaves = "the leaves it adds are the Mes and NYACC archives, both fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text";
    };
    names = addedNames;
    leaves = [
      "mes-77ff40b.tar.gz"
      "nyacc-1.09.1.tar.gz"
    ];
    # config.h is Mes's, and each script and each source of the checks is a
    # file writeText writes.
    texts = [
      "config.h"
      "write-text.kaem"
    ];
  }
  // {
    "every script that runs Mes sets its arena, MES_PREFIX, GUILE_LOAD_PATH, M1 and HEX2" = {
      expr = g.normalised (
        map (drv: [
          drv.name
          (map (pair: [ (builtins.head pair) (g.variable (builtins.head pair) drv) ]) mesEnv)
        ]) runners
      );
      expected = g.normalised (map (name: [ name mesEnv ]) mesRunners);
    };

    "no script writes a path into Mes's source with replace" = {
      expr = [
        (builtins.length written)
        (builtins.filter (with': g.hasInfix "/" with' || g.hasInfix "\${" with') written)
      ];
      expected = [ 3 [ ] ];
    };

    "exec-bit is fixed-output to the NAR hash of the files its program makes, open-0755 and chmod-0755 executable" = {
      expr =
        let
          drv = g.derivationOf "mes.exec-bit";
        in
        [
          drv.env.outputHash
          drv.env.outputHashAlgo
          drv.outputs.out.method
        ];
      expected = [ execBitHash "sha256" "nar" ];
    };
  }
)
