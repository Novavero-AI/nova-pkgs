# binutils, read back as the build driver reads it: what binutils and
# tests/ladder/binutils.nix's checks add to the closure of the seed stdenv's
# tools and applets, which build it.  The rung is full-source only if the one
# leaf it adds is binutils' archive, and it reads no input source but the
# stdenv's own files, the package's patches and compatibility headers, and
# what evaluation writes as text.  The stdenv's setup.sh applies the patches
# and searches the headers only if the derivation names them in the variables
# it reads, patches and buildInputs.  The target is the triple GCC is
# configured for on the next rung, which finds these tools by its name.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  version = "2.41";
  archive = "binutils-${version}.tar.xz";
  patches = [
    "fix-tinycc-attribute.patch"
    "temp-file-binary.patch"
  ];
  target = "i686-w64-mingw32";
  binutilsRoot = "pkgs.binutils";
  stdenvRoots = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
  ];
  roots = stdenvRoots ++ [
    binutilsRoot
    "binutils.version"
    "binutils.answer"
  ];

  binutils = g.derivationOf binutilsRoot;
in
runTests (
  g.rung {
    before = stdenvRoots;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is i686-windows";
      leaves = "the one leaf it adds is binutils' archive, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's files and the package's patches and headers";
    };
    names =
      [
        archive
        "binutils-${version}"
        "answer.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "binutils-get-version"
          "binutils-answer"
        ];
    leaves = [ archive ];
    copied = [
      "compat"
      "config.site"
      "include"
      "setup.sh"
    ] ++ patches;
    texts = [ "write-text.kaem" ];
  }
  // {
    "binutils names its patches and its headers where setup.sh reads them" = {
      expr = [
        (g.wordsOf "patches" binutils)
        (g.wordsOf "buildInputs" binutils)
      ];
      expected = [
        (builtins.concatMap (name: g.sourcesNamed name binutils) patches)
        (g.sourcesNamed "compat" binutils)
      ];
    };

    "binutils is configured for the target GCC is" = {
      expr = g.flagsWith [ "--target=" ] binutils;
      expected = [ "--target=${target}" ];
    };
  }
)
