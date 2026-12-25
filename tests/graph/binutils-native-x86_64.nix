# The native x86_64 binutils, read back as the build driver reads it: what
# binutils-native-x86_64 and tests/ladder/binutils-native-x86_64.nix's checks
# add to the closure of gcc-latest, gcc-x86_64 and binutils-x86_64.  It
# fetches nothing: it builds binutils-x86_64's archive, so it adds no leaf,
# and it reads no input source but the stdenv's own files, its two
# patches and what evaluation writes as text.  Its configure is told
# x86_64-w64-mingw32 as its host and its target; the build runs
# gcc-x86_64's driver and binutils-x86_64's archiver and linker for the
# host by the name of their target, and gcc-latest's driver for the build
# machine by its target's.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  version = "2.46";
  target = "x86_64-w64-mingw32";

  # The target of gcc-latest, the build machine's compiler.
  buildTarget = "i686-w64-mingw32";

  # What starts the flags that name the host or a tool the build runs, the
  # flags in which the native and the cross binutils differ.
  hostAndToolPrefixes = [
    "--host="
    "CC="
    "AR="
    "LD="
    "CC_FOR_BUILD="
  ];
  binutilsNativeRoot = "pkgs.binutils-native-x86_64";
  binutilsX8664Root = "pkgs.binutils-x86_64";
  gccLatestRoot = "pkgs.gcc-latest";
  gccX8664Root = "pkgs.gcc-x86_64";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    gccLatestRoot
    binutilsX8664Root
    gccX8664Root
  ];
  roots = builtBefore ++ [
    binutilsNativeRoot
    "binutils-native-x86_64.import-library"
    "binutils-native-x86_64.link"
    "binutils-native-x86_64.stamps"
  ];

  binutilsNative = g.derivationOf binutilsNativeRoot;
  binutilsCross = g.derivationOf binutilsX8664Root;
  sharedFlags =
    drv:
    builtins.filter (flag: !(builtins.any (prefix: g.hasPrefix prefix flag) hostAndToolPrefixes)) (
      g.wordsOf "configureFlags" drv
    );
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetches is i686-windows";
      leaves = "it adds no leaf, fetching nothing binutils-x86_64 does not";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's files and its two patches";
    };
    names =
      [
        "binutils-${version}"
        "import-library.sh"
        "link.sh"
        "stamps.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "binutils-native-x86_64-import-library"
          "binutils-native-x86_64-link"
          "binutils-native-x86_64-stamps"
        ];
    copied = [
      "config.site"
      "dllpath.patch"
      "implib-timestamp.patch"
      "include"
      "setup.sh"
    ];
    texts = [ "write-text.kaem" ];
    once = true;
  }
  // {
    "binutils-native-x86_64 builds binutils-x86_64's archive, with gcc-latest, gcc-x86_64 and binutils-x86_64 as its build inputs, ./dllpath.patch and ./implib-timestamp.patch" = {
      expr = [
        (g.wordsOf "src" binutilsNative)
        (g.wordsOf "buildInputs" binutilsNative)
        (map g.sourceName (map builtins.baseNameOf (g.wordsOf "patches" binutilsNative)))
      ];
      expected = [
        (g.wordsOf "src" binutilsCross)
        [
          (g.outputOf gccLatestRoot)
          (g.outputOf gccX8664Root)
          (g.outputOf binutilsX8664Root)
        ]
        [
          "dllpath.patch"
          "implib-timestamp.patch"
        ]
      ];
    };

    "binutils-native-x86_64 is configured for x86_64-w64-mingw32 as its host and target with no sysroot, and builds with gcc-x86_64's driver and binutils-x86_64's archiver and linker by their target's name, and gcc-latest's driver for the build machine" = {
      expr = g.flagsWith [
        "--target="
        "--host="
        "--with-sysroot"
        "--with-build-sysroot"
        "CC="
        "CXX="
        "AR="
        "LD="
        "RANLIB="
        "STRIP="
        "CC_FOR_BUILD="
        "CXX_FOR_BUILD="
        "AR_FOR_BUILD="
        "RANLIB_FOR_BUILD="
      ] binutilsNative;
      expected = [
        "--host=${target}"
        "--target=${target}"
        "CC=${target}-gcc"
        "AR=${target}-ar"
        "LD=${target}-ld"
        "CC_FOR_BUILD=${buildTarget}-gcc"
      ];
    };

    "binutils-native-x86_64's other flags are binutils-x86_64's, so its CFLAGS carry no -g and LDFLAGS gives every link --no-insert-timestamp and nothing else" = {
      expr = [
        (sharedFlags binutilsNative)
        (g.flagsWith [
          "CFLAGS="
          "CXXFLAGS="
          "LDFLAGS="
        ] binutilsNative)
      ];
      expected = [
        (sharedFlags binutilsCross)
        [
          "CFLAGS=-O2"
          "LDFLAGS=-Wl,--no-insert-timestamp"
        ]
      ];
    };

    "binutils-native-x86_64 unsets the stdenv's C_INCLUDE_PATH, configures from a build directory beside the source, and builds with NIX_BUILD_CORES jobs and nixpkgs' MAKEINFO" = {
      expr = [
        (g.linesOf "preConfigure" binutilsNative)
        (g.wordsOf "makeFlags" binutilsNative)
        (g.variable "enableParallelBuilding" binutilsNative)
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
