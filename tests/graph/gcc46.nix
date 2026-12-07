# The rung after GCC's core, read back as the build driver reads it: what
# mingw-w64-crt, gcc46 and tests/ladder/gcc46.nix's checks add to the closure
# of the GCC rung, which builds them.  The rung fetches nothing: the runtime
# is compiled from mingw-w64-headers' archive, so it adds no leaf, and it
# reads no input source but the stdenv's own files.  The runtime's configure
# takes the compiler and archiver the environment names, and the stdenv's
# are tcc's, so its preConfigure unsets them, and C_INCLUDE_PATH, which GCC
# reads as well; its flags name the target as the host and the headers'
# output as the sysroot, and its CFLAGS leave out the -g configure would
# add.  gcc46 compiles nothing: busybox's sh copies gcc-core's output and
# the runtime's into one prefix, where the driver, run from there, finds the
# start files and libraries every link names.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "i686-w64-mingw32";
  crtRoot = "pkgs.mingw-w64-crt";
  gcc46Root = "pkgs.gcc46";
  gccCoreRoot = "pkgs.gcc-core";
  headersRoot = "pkgs.mingw-w64-headers";
  binutilsRoot = "pkgs.binutils";
  busyboxRoot = "pkgs.busybox-w32";
  builtBefore = [
    busyboxRoot
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    binutilsRoot
    headersRoot
    "pkgs.mingw-w64-dirent"
    gccCoreRoot
  ];
  roots = builtBefore ++ [
    crtRoot
    gcc46Root
    "gcc46.crt"
    "gcc46.hello"
  ];

  crt = g.derivationOf crtRoot;
  headers = g.derivationOf headersRoot;
  gcc46 = g.derivationOf gcc46Root;
  firstLine = drv: builtins.head (g.lines (g.variable "preConfigure" drv));
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds is i686-windows";
      leaves = "it adds no leaf: every source it builds from is the GCC rung's";
      copied = "it reads no input source but what evaluation writes as text and the stdenv's files";
    };
    names =
      [
        "mingw-w64-crt-8.0.3"
        "gcc-4.6.4"
        "crt.sh"
        "hello.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "mingw-w64-crt-contents"
          "gcc46-hello"
        ];
    copied = [
      "config.site"
      "include"
      "setup.sh"
    ];
    texts = [
      "gcc46.sh"
      "write-text.kaem"
    ];
  }
  // {
    "mingw-w64-crt is built from mingw-w64-headers' archive by gcc-core and binutils, with tcc's variables unset" = {
      expr = [
        (g.wordsOf "src" crt)
        (g.wordsOf "buildInputs" crt)
        (firstLine crt)
      ];
      expected = [
        (g.wordsOf "src" headers)
        [
          (g.outputOf gccCoreRoot)
          (g.outputOf binutilsRoot)
        ]
        "unset CC AR C_INCLUDE_PATH"
      ];
    };

    "mingw-w64-crt's flags name the target as the host, mingw-w64-headers' output as the sysroot, msvcrt and the 32-bit runtime alone, and CFLAGS with no -g" = {
      expr = g.wordsOf "configureFlags" crt;
      expected = [
        "--host=${target}"
        "--with-sysroot=${g.outputOf headersRoot}"
        "--with-default-msvcrt=msvcrt"
        "--enable-lib32"
        "--disable-lib64"
        "--disable-dependency-tracking"
        "CFLAGS=-O2"
      ];
    };

    "mingw-w64-crt builds with NIX_BUILD_CORES jobs and installs with one" = {
      expr = [
        (g.variable "enableParallelBuilding" crt)
        (g.variable "enableParallelInstalling" crt)
      ];
      expected = [
        "1"
        ""
      ];
    };

    "gcc46 compiles nothing: busybox's sh runs its script over gcc-core's output, mingw-w64-crt's and the target's name" = {
      expr = [
        gcc46.builder
        (g.sorted (map (input: input.env.out) (g.inputsOf gcc46)))
        (map (name: g.variable name gcc46) [
          "gccCore"
          "crt"
          "target"
        ])
      ];
      expected = [
        "${g.outputOf busyboxRoot}/bin/busybox.exe"
        (g.sorted (map g.outputOf [
          busyboxRoot
          gccCoreRoot
          crtRoot
        ]))
        [
          (g.outputOf gccCoreRoot)
          (g.outputOf crtRoot)
          target
        ]
      ];
    };
  }
)
