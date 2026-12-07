# The x86_64 binutils, read back as the build driver reads it: what
# binutils-x86_64 and tests/ladder/binutils-x86_64.nix's checks add to the
# closure of gcc-latest and binutils, which build it.  The rung is
# full-source only if the one leaf it adds is the archive nixpkgs fetches and
# it reads no input source but the stdenv's own files and what evaluation
# writes as text.  Its configure is told the target the x86_64 compilers are
# built for, so the tools install under the name they look them up by; the
# build runs gcc-latest's compiler and binutils' archiver and linker by the
# name of their target, since the stdenv's CC, AR and LD are tcc's; its
# CFLAGS leave out the -g configure would add, and every link is told to
# write no time stamp.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  version = "2.46";
  archive = "binutils-with-gold-${version}.tar.bz2";
  target = "x86_64-w64-mingw32";

  # The target of the compiler and tools the build runs.
  host = "i686-w64-mingw32";
  binutilsX8664Root = "pkgs.binutils-x86_64";
  gccLatestRoot = "pkgs.gcc-latest";
  binutilsRoot = "pkgs.binutils";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    binutilsRoot
    gccLatestRoot
  ];
  roots = builtBefore ++ [
    binutilsX8664Root
    "binutils-x86_64.link"
    "binutils-x86_64.stamps"
  ];

  added = g.addedBy builtBefore roots;
  binutils = g.derivationOf binutilsX8664Root;
  outputNamed = name: map (drv: drv.env.out) (builtins.filter (drv: drv.name == name) added);
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is i686-windows";
      leaves = "the one leaf it adds is nixpkgs' binutils archive, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text and the stdenv's files";
    };
    names =
      [
        archive
        "${target}-binutils-${version}"
        "link.sh"
        "stamps.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "binutils-x86_64-link"
          "binutils-x86_64-stamps"
        ];
    leaves = [ archive ];
    copied = [
      "config.site"
      "include"
      "setup.sh"
    ];
    texts = [ "write-text.kaem" ];
    once = true;
  }
  // {
    "binutils-x86_64 names its archive where setup.sh reads it, with gcc-latest and binutils as its build inputs and no patch" = {
      expr = [
        (g.wordsOf "src" binutils)
        (g.wordsOf "buildInputs" binutils)
        (g.wordsOf "patches" binutils)
      ];
      expected = [
        (outputNamed archive)
        [
          (g.outputOf gccLatestRoot)
          (g.outputOf binutilsRoot)
        ]
        [ ]
      ];
    };

    "binutils-x86_64 is configured for x86_64-w64-mingw32 with no sysroot, and builds with gcc-latest's driver and binutils' archiver and linker, by their target's name" = {
      expr = g.flagsWith [
        "--target="
        "--host="
        "--with-sysroot"
        "CC="
        "CXX="
        "AR="
        "LD="
        "RANLIB="
        "STRIP="
      ] binutils;
      expected = [
        "--target=${target}"
        "CC=${host}-gcc"
        "AR=${host}-ar"
        "LD=${host}-ld"
      ];
    };

    "binutils-x86_64's CFLAGS carry no -g, and LDFLAGS gives every link --no-insert-timestamp and nothing else" = {
      expr = g.flagsWith [
        "CFLAGS="
        "CXXFLAGS="
        "LDFLAGS="
      ] binutils;
      expected = [
        "CFLAGS=-O2"
        "LDFLAGS=-Wl,--no-insert-timestamp"
      ];
    };

    "binutils-x86_64 unsets the stdenv's C_INCLUDE_PATH, configures from a build directory beside the source, and builds with NIX_BUILD_CORES jobs and nixpkgs' MAKEINFO" = {
      expr = [
        (g.linesOf "preConfigure" binutils)
        (g.wordsOf "makeFlags" binutils)
        (g.variable "enableParallelBuilding" binutils)
      ];
      expected = [
        [
          "unset C_INCLUDE_PATH"
          "mkdir ../build"
          "cd ../build"
          "configureScript=../binutils-with-gold-${version}/configure"
        ]
        [ "MAKEINFO=true" ]
        "1"
      ];
    };
  }
)
