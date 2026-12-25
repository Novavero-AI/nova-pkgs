# The x86_64 MinGW-w64 runtime, read back as the build driver reads it: what
# mingw-w64-crt-x86_64 and tests/ladder/mingw-w64-x86_64.nix's checks add to
# the closure of gcc-core-x86_64, which compiles it.  It fetches nothing: the
# runtime is compiled from mingw-w64-headers-x86_64's archive, so it adds no
# leaf, and it reads no input source but the stdenv's own files, its patch
# and what evaluation writes as text.  Its configure takes the compiler and
# archiver the environment names, and the stdenv's are tcc's, so its
# preConfigure unsets them, and C_INCLUDE_PATH, which GCC reads as well; its
# flags name x86_64 as the host and the headers' output as the sysroot, and
# its CFLAGS leave out the -g configure would add.  The headers are configured
# for the same C library, the UCRT, from the archive of the i686 rungs'
# headers.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "x86_64-w64-mingw32";
  version = "14.0.0";
  headersRoot = "pkgs.mingw-w64-headers-x86_64";
  crtRoot = "pkgs.mingw-w64-crt-x86_64";
  gccCoreRoot = "pkgs.gcc-core-x86_64";
  binutilsX8664Root = "pkgs.binutils-x86_64";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    headersRoot
    binutilsX8664Root
    gccCoreRoot
  ];
  roots = builtBefore ++ [
    crtRoot
    "mingw-w64-x86_64.crt"
    "mingw-w64-x86_64.hello"
  ];

  headers = g.derivationOf headersRoot;
  headersLatest = g.derivationOf "pkgs.mingw-w64-headers-latest";
  crt = g.derivationOf crtRoot;
  firstLine = drv: builtins.head (g.lines (g.variable "preConfigure" drv));
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetches is i686-windows";
      leaves = "it adds no leaf, fetching nothing mingw-w64-headers-x86_64 does not";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's files and its patch";
    };
    names =
      [
        "mingw-w64-crt-${target}-${version}"
        "crt.sh"
        "hello.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "mingw-w64-x86_64-crt"
          "mingw-w64-x86_64-hello"
        ];
    copied = [
      "config.site"
      "include"
      "setup.sh"
      "tls-key-null.patch"
    ];
    texts = [ "write-text.kaem" ];
    once = true;
  }
  // {
    "mingw-w64-headers-x86_64 is mingw-w64-headers-latest's archive with long-double-stdio.patch, configured in the same directory, for the UCRT" = {
      expr = [
        (g.wordsOf "src" headers)
        (map g.sourceName (map builtins.baseNameOf (g.wordsOf "patches" headers)))
        (g.variable "preConfigure" headers)
        (g.wordsOf "configureFlags" headers)
      ];
      expected = [
        (g.wordsOf "src" headersLatest)
        [ "long-double-stdio.patch" ]
        (g.variable "preConfigure" headersLatest)
        [ "--with-default-msvcrt=ucrt" ]
      ];
    };

    "mingw-w64-crt-x86_64 is built from mingw-w64-headers-x86_64's archive with tls-key-null.patch, by gcc-core-x86_64 and binutils-x86_64, with tcc's variables unset" = {
      expr = [
        (g.wordsOf "src" crt)
        (map g.sourceName (map builtins.baseNameOf (g.wordsOf "patches" crt)))
        (g.wordsOf "buildInputs" crt)
        (firstLine crt)
      ];
      expected = [
        (g.wordsOf "src" headers)
        [ "tls-key-null.patch" ]
        [
          (g.outputOf gccCoreRoot)
          (g.outputOf binutilsX8664Root)
        ]
        "unset CC AR C_INCLUDE_PATH"
      ];
    };

    "mingw-w64-crt-x86_64's flags name x86_64 as the host, mingw-w64-headers-x86_64's output as the sysroot, the UCRT and the 64-bit runtime alone, and CFLAGS with no -g" = {
      expr = g.wordsOf "configureFlags" crt;
      expected = [
        "--host=${target}"
        "--with-sysroot=${g.outputOf headersRoot}"
        "--with-default-msvcrt=ucrt"
        "--disable-lib32"
        "--enable-lib64"
        "--disable-dependency-tracking"
        "CFLAGS=-O2"
      ];
    };

    "mingw-w64-crt-x86_64 builds and installs with NIX_BUILD_CORES jobs" = {
      expr = [
        (g.variable "enableParallelBuilding" crt)
        (g.variable "enableParallelInstalling" crt)
      ];
      expected = [
        "1"
        "1"
      ];
    };
  }
)
