# The stdenv, read back as the build driver reads it: what its wrappers and
# tests/ladder/stdenv.nix's checks, GNU Hello, the set's other five packages
# built with it, flags and prng, add to the closure of the tools it is made
# of, busybox-w32, GNU make, the seed stdenv's applets and the native x86_64
# binutils and GCC.  The leaves it adds are the archives of Hello, sed and
# zlib, every derivation but those fetches is x86_64-windows, and it reads no
# input source but the stdenv's own files, the packages' source directories,
# the flags and prng checks' sources and what evaluation writes as text.  Its
# builds run its own setup.sh, which runs the seed stdenv's and then the
# fixup phase, with the applets, GNU make and the wrappers on PATH and
# neither toolchain's bin directory, whose programs GNU make would run before
# a wrapper of the same name; CC, CXX and LD name the wrappers, AR binutils'
# archiver, and nothing sets the C_INCLUDE_PATH the seed stdenv sets for
# TinyCC; OBJDUMP and STRIP name binutils' programs, WINDRES the windres
# wrapper, and the fixup looks for a DLL in GCC's bin directory first.  The
# wrappers are written from gcc-native-x86_64's drivers and
# binutils-native-x86_64's linker.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "x86_64-w64-mingw32";
  busyboxRoot = "pkgs.busybox-w32";
  gnumakeRoot = "pkgs.gnumake";
  appletsRoot = "pkgs.seedStdenv.applets";
  binutilsNativeRoot = "pkgs.binutils-native-x86_64";
  gccNativeRoot = "pkgs.gcc-native-x86_64";
  toolRoots = [
    busyboxRoot
    gnumakeRoot
    appletsRoot
    binutilsNativeRoot
    gccNativeRoot
  ];
  wrappersRoot = "pkgs.stdenv.cc";
  helloRoot = "stdenv.hello";
  seedHelloRoot = "seed-stdenv.hello";

  # The set's other five packages, built with the stdenv.
  packageRoots = map (name: "stdenv.${name}") [
    "sed"
    "zlib"
    "libgreet"
    "zdemo"
    "greeter"
  ];
  roots = [
    wrappersRoot
    helloRoot
    "stdenv.flags"
    "stdenv.prng"
  ] ++ packageRoots;
  archives = [
    "hello-2.12.3.tar.gz"
    "sed-4.10.tar.xz"
    "zlib-1.3.2.tar.gz"
  ];

  hello = g.derivationOf helloRoot;
  seedHello = g.derivationOf seedHelloRoot;
  wrappers = g.derivationOf wrappersRoot;
  binutilsProgram = program: "${g.outputOf binutilsNativeRoot}/bin/${program}.exe";

  # The script a derivation's builder runs: the second argument, after
  # busybox's applet name, sh.
  scriptOf = drv: if builtins.length drv.args == 2 then builtins.elemAt drv.args 1 else null;
  nameOfPath = path: if path == null then null else g.sourceName (builtins.baseNameOf path);
  configSiteOf = drv: g.variable "CONFIG_SITE" drv;
in
runTests (
  g.rung {
    before = toolRoots;
    inherit roots;
    platform = "x86_64-windows";
    once = true;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is x86_64-windows";
      leaves = "the leaves it adds are the archives of hello, sed and zlib, each fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's own files, the packages' source directories and the flags and prng checks' sources";
    };
    names = archives ++ [
      "gcc-wrapper-16.2.0"
      "hello"
      "stdenv-flags"
      "stdenv-prng"
      "sed"
      "zlib"
      "libgreet"
      "zdemo"
      "greeter"
    ];
    leaves = archives;
    # Two scripts named setup.sh, the stdenv's and the seed stdenv's it runs,
    # and the source directories of libgreet, zdemo and greeter.
    copied = [
      "cc-wrapper.sh"
      "config.site"
      "ld-wrapper.sh"
      "link.specs"
      "setup.sh"
      "setup.sh"
      "src"
      "src"
      "src"
      "stdenv-flags"
      "stdenv-prng"
      "windres-wrapper.sh"
      "wrap.sh"
    ];
    texts = [ ];
  }
  // {
    "hello built with it runs its own setup.sh under busybox's sh, which runs the seed stdenv's, with a config.site that is not the seed stdenv's" = {
      expr = [
        hello.builder
        (nameOfPath (scriptOf hello))
        (scriptOf hello == scriptOf seedHello)
        (g.variable "seedSetup" hello == scriptOf seedHello)
        (nameOfPath (configSiteOf hello))
        (configSiteOf hello == configSiteOf seedHello)
      ];
      expected = [
        "${g.outputOf busyboxRoot}/bin/busybox.exe"
        "setup.sh"
        false
        true
        "config.site"
        false
      ];
    };

    "OBJDUMP and STRIP name binutils-native-x86_64's programs, WINDRES the windres wrapper, and the fixup looks in gcc-native-x86_64's bin directory first" = {
      expr = map (name: g.variable name hello) [
        "OBJDUMP"
        "STRIP"
        "WINDRES"
        "dllSearchPath"
      ];
      expected = [
        (binutilsProgram "objdump")
        (binutilsProgram "strip")
        "windres"
        "${g.outputOf gccNativeRoot}/bin"
      ];
    };

    "its builds' PATH is the seed stdenv's applets, GNU make and the wrappers, with neither toolchain's bin directory on it" = {
      expr = [
        (g.wordsOf "initialPath" hello)
        (g.wordsOf "buildInputs" hello)
      ];
      expected = [
        [
          (g.outputOf appletsRoot)
          (g.outputOf gnumakeRoot)
          (g.outputOf wrappersRoot)
        ]
        [ ]
      ];
    };

    "CC, CXX and LD name the wrappers, AR binutils-native-x86_64's archiver, configure's build is x86_64-w64-mingw32, and nothing sets C_INCLUDE_PATH" = {
      expr = [
        (map (name: g.variable name hello) [
          "CC"
          "CXX"
          "LD"
          "AR"
          "buildTriple"
        ])
        (hello.env ? C_INCLUDE_PATH)
      ];
      expected = [
        [
          "gcc"
          "g++"
          "ld"
          (binutilsProgram "ar")
          target
        ]
        false
      ];
    };

    "the wrappers are written from gcc-native-x86_64's drivers and binutils-native-x86_64's linker and resource compiler" = {
      expr = map (name: g.variable name wrappers) [
        "compilers"
        "linker"
        "windres"
      ];
      expected = [
        "${g.outputOf gccNativeRoot}/bin"
        "${g.outputOf binutilsNativeRoot}/bin/ld.exe"
        (binutilsProgram "windres")
      ];
    };
  }
)
