# The GCC rung, read back as the build driver reads it: what
# mingw-w64-headers, mingw-w64-dirent, gcc-core and
# tests/ladder/gcc-core.nix's checks add to the closure of the seed stdenv's
# tools and binutils, which build them.  The rung is full-source only if the
# leaves it adds are the six sources it names, and it reads no input source
# but the stdenv's own files, gcc-core's patch, the header mingw-w64-dirent
# compiles its source against, and what evaluation writes as text.  The
# stdenv's setup.sh applies the patch only if the derivation names it in
# patches, and gcc-core's preConfigure unpacks gmp, mpfr and mpc from the
# variables that name their archives.  GCC's configure is told where the
# headers, the assembler, the linker and the dirent library are by flags, so
# each has to name the output of the derivation that builds it.  The headers
# are named with --with-headers and never with --with-sysroot: GCC's top
# level hands its options to mpc's configure, whose libtool has a
# --with-sysroot of its own and stops at a path that begins with a drive
# letter, as every store path on Windows does.  --with-headers names the
# include directory of mingw-w64-headers' output, where its configure
# installs them unless a flag moves them.  libgcc is built and installed by
# the same make, without debugging information, which reaches it through the
# target libraries' CFLAGS and through a make variable of GCC's own.
#
# gmp's patch is checked beside this by tests/gmp-bases-digits.sh and
# tests/eval/gmp-bases-digits.nix.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  version = "4.6.4";
  mingwVersion = "8.0.3";
  patch = "fix-tinycc-attribute.patch";
  gmpPatch = "gmp-bases-digits.patch";
  target = "i686-w64-mingw32";

  # The variable gcc-core's preConfigure unpacks each library from, and the
  # archive it names.
  mathArchives = [
    [ "gmpSrc" "gmp-4.3.2.tar.gz" ]
    [ "mpfrSrc" "mpfr-2.4.2.tar.gz" ]
    [ "mpcSrc" "mpc-1.0.3.tar.gz" ]
  ];
  archives = [
    "gcc-core-${version}.tar.gz"
    "mingw-w64-v${mingwVersion}.tar.bz2"
    "dirent.c"
  ] ++ map (pair: builtins.elemAt pair 1) mathArchives;

  gccCoreRoot = "pkgs.gcc-core";
  headersRoot = "pkgs.mingw-w64-headers";
  direntRoot = "pkgs.mingw-w64-dirent";
  binutilsRoot = "pkgs.binutils";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    binutilsRoot
  ];
  roots = builtBefore ++ [
    headersRoot
    direntRoot
    gccCoreRoot
    "gcc-core.version"
    "gcc-core.answer"
  ];

  added = g.addedBy builtBefore roots;
  gccCore = g.derivationOf gccCoreRoot;
  headers = g.derivationOf headersRoot;
  outputNamed = name: map (drv: drv.env.out) (builtins.filter (drv: drv.name == name) added);
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetches is i686-windows";
      leaves = "the leaves it adds are its six sources, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's files, its two patches and the dirent header";
    };
    names =
      archives
      ++ [
        "mingw-w64-headers-${mingwVersion}"
        "gcc-core-${version}"
        "answer.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "mingw-w64-dirent-${mingwVersion}"
          "gcc-core-get-version"
          "gcc-core-answer"
        ];
    leaves = archives;
    copied = [
      "config.site"
      "config.site"
      patch
      gmpPatch
      "include"
      "include"
      "include"
      "setup.sh"
      "setup.sh"
    ];
    texts = [ "write-text.kaem" ];
  }
  // {
    "gcc-core names its patch, its build inputs and its three libraries' archives where setup.sh and preConfigure read them" = {
      expr = [
        (g.wordsOf "patches" gccCore)
        (g.wordsOf "buildInputs" gccCore)
        (map (pair: g.wordsOf (builtins.head pair) gccCore) mathArchives)
      ];
      expected = [
        (g.sourcesNamed patch gccCore)
        [
          (g.outputOf direntRoot)
          (g.outputOf binutilsRoot)
        ]
        (map (pair: outputNamed (builtins.elemAt pair 1)) mathArchives)
      ];
    };

    "gcc-core names gmp's patch and applies it once preConfigure has unpacked gmp" = {
      expr = [
        (g.wordsOf "gmpPatch" gccCore)
        (g.take 3 (g.dropWhile (line: line != "tar xf \"$gmpSrc\"") (g.linesOf "preConfigure" gccCore)))
      ];
      expected = [
        (g.sourcesNamed gmpPatch gccCore)
        [
          "tar xf \"$gmpSrc\""
          "mv gmp-4.3.2 gmp"
          "(cd gmp && patch -p1 -i \"$gmpPatch\")"
        ]
      ];
    };

    "gcc-core's flags name the target binutils is configured for and the outputs of the headers, binutils and the dirent library, and no sysroot" = {
      expr = g.flagsWith [
        "--target="
        "--with-headers"
        "--with-sysroot"
        "--with-build-sysroot"
        "--with-as="
        "--with-ld="
        "--with-stage1-libs="
      ] gccCore;
      expected = [
        "--target=${target}"
        "--with-headers=${g.outputOf headersRoot}/include"
        "--with-as=${g.outputOf binutilsRoot}/bin/${target}-as.exe"
        "--with-ld=${g.outputOf binutilsRoot}/bin/${target}-ld.exe"
        "--with-stage1-libs=${g.outputOf direntRoot}/lib/libdirent.a"
      ];
    };

    "gcc-core builds and installs the compiler and libgcc, make running NIX_BUILD_CORES jobs with its makeFlags" = {
      expr = map (name: g.variable name gccCore) [
        "buildPhase"
        "installPhase"
        "enableParallelBuilding"
        "enableParallelInstalling"
      ];
      expected = [
        "make \${enableParallelBuilding:+-j$NIX_BUILD_CORES} $makeFlags all-gcc all-target-libgcc"
        "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} $makeFlags install-gcc install-target-libgcc"
        "1"
        "1"
      ];
    };

    "gcc-core passes configure CFLAGS_FOR_TARGET=-O2 and make LIBGCC2_DEBUG_CFLAGS=-g0, the two settings that keep -g from libgcc" = {
      expr = [
        (g.flagsWith [ "CFLAGS_FOR_TARGET=" ] gccCore)
        (g.wordsOf "makeFlags" gccCore)
      ];
      expected = [
        [ "CFLAGS_FOR_TARGET=-O2" ]
        [ "LIBGCC2_DEBUG_CFLAGS=-g0" ]
      ];
    };

    "mingw-w64-headers is configured in its own directory, for msvcrt, with no flag that moves the include directory gcc-core names" = {
      expr = [
        (g.variable "preConfigure" headers)
        (g.wordsOf "configureFlags" headers)
      ];
      expected = [
        "cd mingw-w64-headers"
        [ "--with-default-msvcrt=msvcrt" ]
      ];
    };
  }
)
