# GNU make, read back as the build driver reads it: what make and
# tests/ladder/gnumake.nix's checks add to the closure of tinycc-native,
# which compiles it.  The rung is full-source only if the one leaf it adds is
# make's archive and it reads no input source but the scripts and the import
# library evaluation writes.  make's script runs tinycc-native, so it names
# the headers that compiler reads in C_INCLUDE_PATH, as tinycc-native's own
# library script does, and no C string literal its edits write names a store
# path.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  version = "4.4.1";
  tinyccRoots = [
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
  ];
  roots = tinyccRoots ++ [
    "pkgs.gnumake"
    "gnumake.version"
    "gnumake.pattern-rule"
  ];

  added = g.addedBy tinyccRoots roots;

  # Each kaem.runCommand adds its script, written by writeText as
  # <name>-builder.
  addedNames =
    [
      "make-${version}.tar.gz"
      "pattern-rule.mk"
      "greeting.in"
    ]
    ++ builtins.concatMap
      (name: [
        name
        "${name}-builder"
      ])
      [
        "gnumake-${version}"
        "gnumake-get-version"
        "gnumake-pattern-rule"
      ];
in
runTests (
  g.rung {
    before = tinyccRoots;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is i686-windows";
      leaves = "the one leaf it adds is make's archive, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text";
    };
    names = addedNames;
    leaves = [ "make-${version}.tar.gz" ];
    texts = [
      "advapi32.def"
      "write-text.kaem"
    ];
  }
  // {
    "make's script runs tinycc-native with the headers its library script names" = {
      expr = map (drv: [ drv.name (g.variable "C_INCLUDE_PATH" drv) ]) (
        builtins.filter (
          drv:
          let
            script = g.scriptOf drv;
          in
          script != null && g.hasInfix "/bin/tcc.exe " script
        ) added
      );
      expected = [
        [
          "gnumake-${version}"
          (g.variable "C_INCLUDE_PATH" (g.derivationOf "pkgs.tinycc-native.libs"))
        ]
      ];
    };

    # One per include or library directory the edits remove.
    "no C string literal make's edits write names a store path" = {
      expr =
        let
          strings = builtins.concatMap g.cStrings (g.scriptsOf added);
        in
        [
          (builtins.length strings)
          (builtins.filter (text: g.hasInfix "\${NIX_STORE}" text) strings)
        ];
      expected = [
        5
        [ ]
      ];
    };
  }
)
