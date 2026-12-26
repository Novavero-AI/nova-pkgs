# The stdenv, read back as the build driver reads it: what its wrappers, the
# stdenv derivation and tests/ladder/stdenv.nix's checks, GNU Hello, four
# more packages built with it, flags, names, prng, graphics and phases, add
# to the closure of the tools it is made of, busybox-w32, GNU make, the seed
# stdenv's applets, the native x86_64 binutils and GCC, and bash, gnumake-native
# and dllpath with the bootstrap stdenv's wrappers they are built with.  The
# leaves it adds are nixpkgs' setup.sh and the archives of Hello, sed and
# zlib, every derivation but those
# fetches is x86_64-windows, and it reads no input source but the stdenv's own
# files, the packages' source directories, the checks' sources and what
# evaluation writes as text.  Its builds are run by bash, which sources the
# stdenv derivation's setup, nixpkgs' setup.sh behind the stdenv's hooks,
# with its tools, bash, the applets and gnumake-native, on PATH, and the wrappers its
# hooks' cc input puts there, and neither toolchain's bin directory, whose programs GNU
# make would run before a wrapper of the same name; CC, CXX and LD name the
# wrappers, AR binutils' archiver, and nothing sets the C_INCLUDE_PATH the
# seed stdenv sets for TinyCC; OBJDUMP and STRIP name binutils' programs,
# WINDRES the windres wrapper, DLLPATH dllpath, and the fixup looks for a
# DLL in GCC's bin directory first.  Its wrappers are programs
# makeBinaryWrapper makes, and those and the bootstrap stdenv's are written
# from gcc-native-x86_64's drivers and binutils-native-x86_64's linker.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "x86_64-w64-mingw32";
  busyboxRoot = "pkgs.busybox-w32";
  gnumakeRoot = "pkgs.gnumake";
  nativeMakeRoot = "pkgs.gnumake-native";
  appletsRoot = "pkgs.seedStdenv.applets";
  binutilsNativeRoot = "pkgs.binutils-native-x86_64";
  gccNativeRoot = "pkgs.gcc-native-x86_64";
  bashRoot = "pkgs.bash";
  dllpathRoot = "pkgs.dllpath";
  toolRoots = [
    busyboxRoot
    gnumakeRoot
    appletsRoot
    binutilsNativeRoot
    gccNativeRoot
    nativeMakeRoot
    bashRoot
    dllpathRoot
  ];
  bootstrapWrappersRoot = "pkgs.bootstrapStdenv.cc";
  makeWrapperRoot = "pkgs.makeBinaryWrapper";
  toolsRoot = "pkgs.stdenv.tools";
  wrappersRoot = "pkgs.stdenv.cc";
  stdenvRoot = "pkgs.stdenv";
  helloRoot = "stdenv.hello";
  seedHelloRoot = "seed-stdenv.hello";

  # Two more of the set's packages and two of its test programs, built
  # with the stdenv.
  packageRoots = map (name: "stdenv.${name}") [
    "gnused"
    "zlib"
    "libgreet"
    "greeter"
  ];
  roots = [
    toolsRoot
    wrappersRoot
    stdenvRoot
    helloRoot
    "stdenv.flags"
    "stdenv.prng"
    "stdenv.graphics"
    "stdenv.phases"
    "stdenv.wrappers"
    "stdenv.names"
  ] ++ packageRoots;
  archives = [
    "hello-2.12.3.tar.gz"
    "sed-4.10.tar.xz"
    "zlib-1.3.2.tar.gz"
  ];

  hello = g.derivationOf helloRoot;
  seedHello = g.derivationOf seedHelloRoot;
  stdenv = g.derivationOf stdenvRoot;
  tools = g.derivationOf toolsRoot;
  makeWrapper = g.derivationOf makeWrapperRoot;
  wrappers = g.derivationOf wrappersRoot;
  bootstrapWrappers = g.derivationOf bootstrapWrappersRoot;
  toolchainVariables = [
    "compilers"
    "linker"
    "windres"
    "specs"
  ];
  binutilsProgram = program: "${g.outputOf binutilsNativeRoot}/bin/${program}.exe";
  bashProgram = "${g.outputOf bashRoot}/bin/bash.exe";
  shellProgram = "${g.outputOf toolsRoot}/bin/bash.exe";

  # The name of a file of this repository a derivation reads, from its store
  # path.
  nameOfPath = path: g.sourceName (builtins.baseNameOf path);
  configSiteOf = drv: g.variable "CONFIG_SITE" drv;

  # What a derivation's arguments are, the files of this repository by their
  # names and any other argument as it is.
  argumentNames =
    drv:
    map (argument: if g.hasPrefix "${g.storeDir}/" argument then nameOfPath argument else argument) drv.args;

  # The revision of nixpkgs whose setup.sh the stdenv sources, and the
  # SHA-256 of that file.
  nixpkgsRevision = "5eb598da22ce76bc18ec85ecc1de66ca838b3514";
  setupScriptHash = "6d4bedeeb9a40cca94eed15bea2ce3ab77f65908470c62b62399ba9b04ac02ab";
  setupScript = builtins.head (builtins.filter (drv: drv.name == "setup.sh") (g.needed [ stdenvRoot ]));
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
      leaves = "the leaves it adds are nixpkgs' setup.sh and the archives of hello, sed and zlib, each fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's own files, the packages' source directories and the flags, prng and graphics checks' sources";
    };
    names = archives ++ [
      "gcc-binary-wrapper-16.2.0"
      "make-binary-wrapper-hook"
      "hello"
      "setup.sh"
      "stdenv-flags"
      "stdenv-graphics"
      "stdenv-names"
      "stdenv-phases"
      "stdenv-prng"
      "stdenv-wrappers"
      "stdenv-windows"
      "stdenv-windows-tools"
      "gnused"
      "zlib"
      "libgreet"
      "greeter"
    ];
    leaves = [ "setup.sh" ] ++ archives;
    # The builder scripts, makeBinaryWrapper's files, the stdenv's
    # config.site and the source directories of libgreet and greeter.
    copied = [
      "builder.sh"
      "bundle-dlls.sh"
      "config.site"
      "configure.sh"
      "default-builder.sh"
      "dependency-flags.sh"
      "dll-paths.sh"
      "dllpath.specs"
      "launcher.h"
      "license-files.sh"
      "link.specs"
      "make-binary-wrapper.sh"
      "source-stdenv.sh"
      "src"
      "src"
      "stdenv-builder.sh"
      "stdenv-flags"
      "stdenv-graphics"
      "stdenv-names"
      "stdenv-phases"
      "stdenv-prng"
      "stdenv-wrappers"
      "tools.sh"
      "unpack.sh"
      "utf-8-long-paths.manifest"
      "utf-8.manifest"
      "wrap-cc.sh"
    ];
    texts = [ ];
  }
  // {
    "hello built with it is run by bash, which sources the stdenv's setup and then genericBuild, with a config.site that is not the seed stdenv's" = {
      expr = [
        hello.builder
        (argumentNames hello)
        (g.variable "stdenv" hello)
        (nameOfPath (configSiteOf hello))
        (configSiteOf hello == configSiteOf seedHello)
        (hello.env ? CONFIG_SHELL)
      ];
      expected = [
        shellProgram
        [
          "-e"
          "source-stdenv.sh"
          "default-builder.sh"
        ]
        stdenv.env.out
        "config.site"
        false
        false
      ];
    };

    "the stdenv is a derivation whose builder is bash, which is its shell, fetched setup.sh behind its hooks, and a preHook that sets no self rpath and has busybox's sh leave make to PATH" = {
      expr = [
        stdenv.builder
        (argumentNames stdenv)
        (g.variable "shell" stdenv)
        (g.variable "setup" stdenv)
        (map nameOfPath (g.take 6 (g.wordsOf "defaultNativeBuildInputs" stdenv)))
        (g.drop 6 (g.wordsOf "defaultNativeBuildInputs" stdenv))
        (map (line: g.hasInfix line (g.variable "preHook" stdenv)) [
          "export NIX_NO_SELF_RPATH=1"
          "export BB_OVERRIDE_APPLETS=make"
        ])
      ];
      expected = [
        shellProgram
        [
          "-e"
          "stdenv-builder.sh"
        ]
        shellProgram
        setupScript.env.out
        [
          "dependency-flags.sh"
          "unpack.sh"
          "configure.sh"
          "dll-paths.sh"
          "bundle-dlls.sh"
          "license-files.sh"
        ]
        [ wrappers.env.out ]
        [
          true
          true
        ]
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

    "OBJDUMP, RANLIB and STRIP name binutils-native-x86_64's programs, WINDRES the windres wrapper, DLLPATH dllpath's program, and the fixup looks in gcc-native-x86_64's bin directory first" = {
      expr = map (name: g.variable name hello) [
        "OBJDUMP"
        "RANLIB"
        "STRIP"
        "WINDRES"
        "DLLPATH"
        "dllSearchPath"
      ];
      expected = [
        (binutilsProgram "objdump")
        (binutilsProgram "ranlib")
        (binutilsProgram "strip")
        "windres"
        "${g.outputOf dllpathRoot}/bin/dllpath.exe"
        "${g.outputOf gccNativeRoot}/bin"
      ];
    };

    "its tools are bash, the seed stdenv's applets and gnumake-native, which bash puts in one directory with their manifests" = {
      expr = [
        tools.builder
        (argumentNames tools)
        (map (name: g.variable name tools) [
          "bash"
          "applets"
          "make"
        ])
        (nameOfPath (g.variable "manifest" tools))
        (nameOfPath (g.variable "longPathsManifest" tools))
      ];
      expected = [
        bashProgram
        [
          "-e"
          "tools.sh"
        ]
        [
          (g.outputOf bashRoot)
          (g.outputOf appletsRoot)
          (g.outputOf nativeMakeRoot)
        ]
        "utf-8.manifest"
        "utf-8-long-paths.manifest"
      ];
    };

    "its builds' PATH is its tools and the wrappers its hooks' cc input adds, with neither toolchain's bin directory on it" = {
      expr = [
        (g.wordsOf "initialPath" stdenv)
        (g.wordsOf "buildInputs" hello)
      ];
      expected = [
        [ (g.outputOf toolsRoot) ]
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

    "the bootstrap stdenv's wrappers are written from gcc-native-x86_64's drivers and binutils-native-x86_64's linker and resource compiler" = {
      expr = map (name: g.variable name bootstrapWrappers) [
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

    "the stdenv's wrappers are made by bash with makeBinaryWrapper, from the same drivers, linker, resource compiler and specs as the bootstrap stdenv's, and from binutils-native-x86_64's other programs" = {
      expr = [
        wrappers.builder
        (argumentNames wrappers)
        (g.variable "applets" wrappers)
        (g.variable "makeBinaryWrapper" wrappers)
        (map (name: g.variable name wrappers) toolchainVariables)
        (g.variable "binutils" wrappers)
      ];
      expected = [
        shellProgram
        [
          "-e"
          "wrap-cc.sh"
        ]
        (g.outputOf appletsRoot)
        makeWrapper.env.out
        (map (name: g.variable name bootstrapWrappers) toolchainVariables)
        "${g.outputOf binutilsNativeRoot}/bin"
      ];
    };

    "makeBinaryWrapper compiles with gcc-native-x86_64's driver" = {
      expr = [
        makeWrapper.builder
        (g.variable "cc" makeWrapper)
      ];
      expected = [
        bashProgram
        "${g.outputOf gccNativeRoot}/bin/gcc.exe"
      ];
    };
  }
)
