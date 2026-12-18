# TinyCC, read back as the build driver reads it: what the rounds from
# tinycc-boot-mes to tinycc-native and tests/ladder/tinycc.nix's checks add
# to the closure of the Mes rung they run on.  The rung is full-source only if
# the leaves it adds are the two TinyCC archives and it reads no input source
# but the scripts evaluation writes.  The builder spells a store path with a
# backslash, which starts an escape in a C string, so no script puts a store
# path between the escaped quotes a -D or a replace turns into a C string
# literal, and every script that runs tcc names the headers it compiles
# against in C_INCLUDE_PATH instead, then Mes's when the tcc it runs is on Mes
# libc.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  version = "unstable-2024-07-07";
  rev = "ea3900f6d5e71776c5cfabcabee317652e3a19ee";
  upstreamVersion = "unstable-2025-12-03";
  upstreamRev = "cb41cbfe717e4c00d7bb70035cda5ee5f0ff9341";

  tools = map (name: "pkgs.stage0-pe32.${name}") [
    "kaem"
    "mescc-tools"
    "mescc-tools-extra"
  ];
  mesRoots =
    tools
    ++ map (name: "pkgs.mes.${name}") [
      "nyacc"
      "srcPost"
      "libs"
      "compiler"
      "libc"
    ];

  # The first round of janneke's source and the last, which is built from
  # all the others, both rounds of TinyCC's own on Mes libc, and both native
  # rounds.
  tinyccRoots = map (path: "pkgs.${path}") [
    "tinycc.boot-mes.compiler"
    "tinycc.boot-mes.libs"
    "tinycc.bootstrappable.compiler"
    "tinycc.bootstrappable.libs"
    "tinycc-mes.prev.compiler"
    "tinycc-mes.prev.libs"
    "tinycc-mes.compiler"
    "tinycc-mes.libs"
    "tinycc-native.prev.compiler"
    "tinycc-native.prev.libs"
    "tinycc-native.compiler"
    "tinycc-native.libs"
  ];
  checks = map (name: "tinycc.${name}") [
    "boot-mes"
    "hello"
    "bootstrappable"
    "bootstrappable-hello"
    "bootstrappable-float"
    "mes"
    "mes-hello"
    "mes-float"
    "mes-printf-float"
    "native"
    "native-search-dirs"
    "native-mingw32"
    "native-hello"
    "native-float"
    "native-printf-float"
    "native-winsock"
    "native-math"
    "native-relocatable"
  ];
  roots = mesRoots ++ tinyccRoots ++ checks;

  added = g.addedBy mesRoots roots;
  prefix = (import ../.. { }).mes.srcPrefix;

  # Each round of janneke's source, in the order each compiles the next, and
  # then each round of TinyCC's own.
  rounds = [
    "tinycc-boot-mes"
    "tinycc-boot0"
    "tinycc-boot1"
    "tinycc-boot2"
    "tinycc-boot3"
    "tinycc-bootstrappable"
  ];
  mesRounds = [
    "tinycc-mes-boot"
    "tinycc-mes"
  ];
  # The native rounds, the first compiled by tinycc-mes.
  nativeRounds = [
    "tinycc-native-boot"
    "tinycc-native"
  ];
  # What a round's library is compiled in, each by that round's tcc.
  libraryParts = [
    "crt"
    "libtcc1.a"
    "libc.a"
    "libgetopt.a"
  ];

  tccRunnerChecks = [
    "tinycc-boot-mes-get-version"
    "tinycc-boot-mes-hello"
    "tinycc-bootstrappable-get-version"
    "tinycc-bootstrappable-hello"
    "tinycc-bootstrappable-float"
  ];
  mesRunnerChecks = [
    "tinycc-mes-get-version"
    "tinycc-mes-hello"
    "tinycc-mes-float"
    "tinycc-mes-printf-float"
  ];
  nativeRunnerChecks = [
    "tinycc-native-get-version"
    "tinycc-native-search-dirs"
    "tinycc-native-mingw32"
    "tinycc-native-hello"
    "tinycc-native-float"
    "tinycc-native-printf-float"
    "tinycc-native-winsock"
    "tinycc-native-math"
    "tinycc-native-relocatable"
  ];

  roundParts =
    pnames: suffix: parts:
    builtins.concatMap (
      pname:
      [
        "${pname}-${suffix}"
        "${pname}-libs-${suffix}"
      ]
      ++ parts
    ) pnames;

  # Each kaem.runCommand adds its script, written by writeText as
  # <name>-builder.
  addedNames =
    [
      "tinycc-${rev}.tar.gz"
      "tinycc-${upstreamRev}.tar.gz"
      "hello.c"
      "float.c"
      "printf-float.c"
      "mingw32.c"
      "winsock.c"
      "math.c"
      "relocatable.c"
    ]
    ++ builtins.concatMap
      (name: [
        name
        "${name}-builder"
      ])
      (
        [ "tinycc-bootstrappable-${version}-source" ]
        ++ roundParts rounds version libraryParts
        ++ tccRunnerChecks
        ++ [
          "tinycc-${upstreamVersion}-source"
          "tccdefs-${upstreamVersion}"
        ]
        ++ roundParts mesRounds upstreamVersion libraryParts
        ++ mesRunnerChecks
        ++ [ "tinycc-mes-win32-libs-${upstreamVersion}" ]
        ++ roundParts nativeRounds upstreamVersion [ ]
        ++ nativeRunnerChecks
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
          "${g.outputOf "pkgs.mes.nyacc"}/share/nyacc-1.09.1/module"
        ]
      ))
    ]
    [ "M1" "${g.outputOf "pkgs.stage0-pe32.mescc-tools"}/bin/M1.exe" ]
    [ "HEX2" "${g.outputOf "pkgs.stage0-pe32.mescc-tools"}/bin/hex2.exe" ]
  ];
  mesRunners = [ "tinycc-boot-mes-${version}" ];

  # The derivations of the rung whose script runs one of the programs, as
  # the first word of a line.
  runners =
    programs:
    builtins.filter (
      drv:
      let
        script = g.scriptOfArgument drv;
      in
      script != null
      && builtins.any (command: builtins.any (program: g.hasSuffix program command) programs) (
        g.commandsOf script
      )
    ) added;

  # A TinyCC source tree, and its include directory, then Mes's.
  treeOf =
    name: tree:
    builtins.concatStringsSep "" (
      map (drv: drv.env.out) (builtins.filter (drv: drv.name == name) added)
    )
    + "/${tree}";
  mesInclude = "${prefix}/include";
  jannekeInclude =
    treeOf "tinycc-bootstrappable-${version}-source" "tinycc-${rev}" + "/include;" + mesInclude;
  upstreamTree = treeOf "tinycc-${upstreamVersion}-source" "tinycc-${upstreamRev}";
  upstreamInclude = upstreamTree + "/include;" + mesInclude;
  # TinyCC's own headers, the C library's and the Windows API's.
  win32Include = builtins.concatStringsSep ";" [
    "${upstreamTree}/include"
    "${upstreamTree}/win32/include"
    "${upstreamTree}/win32/include/winapi"
  ];

  # The scripts a tcc of janneke's source runs in: every library part of its
  # rounds, every round's tcc but the first, which MesCC compiles, the
  # checks, and what tinycc-bootstrappable compiles of TinyCC's own source,
  # c2str and tinycc-mes-boot's tcc.
  jannekeRunners =
    builtins.concatMap (_: libraryParts) rounds
    ++ map (pname: "${pname}-${version}") (builtins.tail rounds)
    ++ tccRunnerChecks
    ++ [
      "tccdefs-${upstreamVersion}"
      "tinycc-mes-boot-${upstreamVersion}"
    ];
  # The scripts a tcc of TinyCC's own source on Mes libc runs in to compile
  # against Mes libc: its rounds' library parts, tinycc-mes's tcc and the
  # checks.
  upstreamRunners =
    builtins.concatMap (_: libraryParts) mesRounds
    ++ [ "tinycc-mes-${upstreamVersion}" ]
    ++ mesRunnerChecks;
  # The scripts tinycc-mes runs in to compile against the Windows headers:
  # the runtime the first native tcc links with, and that tcc.
  mesWin32Runners = [
    "tinycc-mes-win32-libs-${upstreamVersion}"
    "tinycc-native-boot-${upstreamVersion}"
  ];
  # The scripts a native tcc runs in: each round's runtime, the second
  # round's tcc and the checks.
  nativeRunners =
    map (pname: "${pname}-libs-${upstreamVersion}") nativeRounds
    ++ [ "tinycc-native-${upstreamVersion}" ]
    ++ nativeRunnerChecks;

  scriptsOfAdded = g.unique (g.scriptsOfArgument added);
in
runTests (
  g.rung {
    before = mesRoots;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is i686-windows";
      leaves = "the two leaves it adds are the TinyCC archives, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text";
    };
    names = addedNames;
    leaves = [
      "tinycc-${rev}.tar.gz"
      "tinycc-${upstreamRev}.tar.gz"
    ];
    # config_tccdefs.h is TinyCC's, and each script and each source of the
    # checks is a file writeText writes.
    texts = [
      "config_tccdefs.h"
      "write-text.kaem"
    ];
  }
  // {
    "every script that runs Mes sets its arena, MES_PREFIX, GUILE_LOAD_PATH, M1 and HEX2" = {
      expr = g.normalised (
        map (drv: [
          drv.name
          (map (pair: [ (builtins.head pair) (g.variable (builtins.head pair) drv) ]) mesEnv)
        ]) (runners [ "/bin/mes-m2.exe" "/bin/mes.exe" ])
      );
      expected = g.normalised (map (name: [ name mesEnv ]) mesRunners);
    };

    "every script that runs tcc names the headers it compiles against in C_INCLUDE_PATH, then Mes's for a tcc on Mes libc" = {
      expr = g.normalised (
        map (drv: [ drv.name (g.variable "C_INCLUDE_PATH" drv) ]) (runners [ "/bin/tcc.exe" ])
      );
      expected = g.normalised (
        map (name: [ name jannekeInclude ]) jannekeRunners
        ++ map (name: [ name upstreamInclude ]) upstreamRunners
        ++ map (name: [ name "${win32Include};${mesInclude}" ]) mesWin32Runners
        ++ map (name: [ name win32Include ]) nativeRunners
      );
    };

    # Nine per Mes round's compile, five per native round's, and four in the
    # edits TinyCC's own source gets: the format of nixpkgs' i386-asm.c
    # replacement, the two PATHSEP values, and the name of the -dynamicbase
    # option.
    "no C string literal a script passes in a -D or writes with replace names a store path" = {
      expr =
        let
          strings = builtins.concatMap g.cStrings scriptsOfAdded;
        in
        [
          (builtins.length strings)
          (builtins.filter (text: g.hasInfix "\${NIX_STORE}" text) strings)
        ];
      expected = [
        (9 * (builtins.length rounds + builtins.length mesRounds) + 5 * builtins.length nativeRounds + 4)
        [ ]
      ];
    };

    # A native round's tcc.exe carries a base relocation table, and so does
    # every program it links, since its switches give each link the option.
    "each native round links tcc.exe with -dynamicbase and switches it on for every link it makes" = {
      expr = map (
        pname:
        let
          script = g.scriptOfArgument (
            builtins.head (builtins.filter (drv: drv.name == "${pname}-${upstreamVersion}") added)
          );
        in
        [
          (builtins.elem "-Wl,-dynamicbase" (g.words script))
          (g.cStrings script)
        ]
      ) nativeRounds;
      expected = map (_: [
        true
        [
          ""
          "{B}"
          ""
          "-D__MINGW32__=1 -Wl,-dynamicbase"
          "0.9.28-${upstreamVersion}"
        ]
      ]) nativeRounds;
    };
  }
)
