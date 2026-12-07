# The current MinGW-w64, read back as the build driver reads it: what
# mingw-w64-headers-latest, mingw-w64-crt-latest and
# tests/ladder/mingw-w64-latest.nix's checks add to the closure of gcc10,
# which compiles the runtime.  The rung is full-source only if the one leaf it
# adds is the release's archive and it reads no input source but the stdenv's
# own files and what evaluation writes as text.  The headers install from the
# archive's own directory, for msvcrt.dll.  The runtime is compiled from the
# headers' archive, against the headers' output, which its flags name as the
# sysroot; its configure takes the compiler and archiver the environment
# names, and the stdenv's are tcc's, so its preConfigure unsets them, and
# C_INCLUDE_PATH, which GCC reads as well; and its CFLAGS leave out the -g
# configure would add.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "i686-w64-mingw32";
  version = "14.0.0";
  archive = "mingw-w64-v${version}.tar.bz2";
  headersRoot = "pkgs.mingw-w64-headers-latest";
  crtRoot = "pkgs.mingw-w64-crt-latest";
  gcc10Root = "pkgs.gcc10";
  binutilsRoot = "pkgs.binutils";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    binutilsRoot
    gcc10Root
  ];
  roots = builtBefore ++ [
    headersRoot
    crtRoot
    "mingw-w64-latest.crt"
    "mingw-w64-latest.hello"
  ];

  added = g.addedBy builtBefore roots;
  headers = g.derivationOf headersRoot;
  crt = g.derivationOf crtRoot;

  # What preConfigure runs before it moves to the build directory.
  firstLine = drv: builtins.head (g.lines (g.variable "preConfigure" drv));
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is i686-windows";
      leaves = "the one leaf it adds is MinGW-w64's release archive, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text and the stdenv's files";
    };
    names =
      [
        archive
        "mingw-w64-headers-${version}"
        "mingw-w64-crt-${version}"
        "crt.sh"
        "hello.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "mingw-w64-latest-crt"
          "mingw-w64-latest-hello"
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
    "mingw-w64-headers-latest is configured in its own directory, for msvcrt, from the archive" = {
      expr = [
        (g.variable "preConfigure" headers)
        (g.wordsOf "configureFlags" headers)
        (map (drv: drv.name) (
          builtins.filter (drv: g.isLeaf drv && builtins.elem drv.env.out (g.wordsOf "src" headers)) added
        ))
      ];
      expected = [
        "cd mingw-w64-headers"
        [ "--with-default-msvcrt=msvcrt" ]
        [ archive ]
      ];
    };

    "mingw-w64-crt-latest is built from mingw-w64-headers-latest's archive by gcc10 and binutils, with tcc's variables unset" = {
      expr = [
        (g.wordsOf "src" crt)
        (g.wordsOf "buildInputs" crt)
        (firstLine crt)
      ];
      expected = [
        (g.wordsOf "src" headers)
        [
          (g.outputOf gcc10Root)
          (g.outputOf binutilsRoot)
        ]
        "unset CC AR C_INCLUDE_PATH"
      ];
    };

    "mingw-w64-crt-latest's flags name the target as the host, mingw-w64-headers-latest's output as the sysroot, msvcrt and the 32-bit runtime alone, and CFLAGS with no -g" = {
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

    "mingw-w64-crt-latest builds and installs with NIX_BUILD_CORES jobs" = {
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
