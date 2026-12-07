# The GCC 10 rung, read back as the build driver reads it: what gcc10 and
# tests/ladder/gcc10.nix's checks add to the closure of the rungs before it,
# gcc46-cxx, which builds it, and the first MinGW-w64's headers and runtime.
# The rung is full-source only if the four leaves it adds are the archives of
# GCC, GMP, MPFR and MPC, and it reads no input source but the stdenv's own
# files, its patch and what evaluation writes as text; the stdenv's setup.sh
# unpacks GCC's (src) and preConfigure the other three, into the directories
# of GCC's tree its configure builds them from.  Its configure is told by
# flags where MinGW-w64's headers and runtime, the assembler and the linker
# are, and which compilers, archiver and linker the build runs, so each has to
# name the output of the derivation that builds it, or the target's name
# binutils and gcc46-cxx install their programs under.  Every flag that sets a
# compiler's options leaves out the -g whose debugging information would name
# the build directory, libgcc's own -g is stripped after the install, and
# every link and strip is told to write no time stamp.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "i686-w64-mingw32";
  version = "10.4.0";

  # GMP, MPFR and MPC, each with the release of it the rung builds in GCC's
  # tree.
  libraries = [
    [ "gmp" "6.2.1" ]
    [ "mpfr" "4.2.2" ]
    [ "mpc" "1.4.1" ]
  ];

  # The variable the rung names each archive in, with the archive's name.
  archives =
    [
      [ "src" "gcc-${version}.tar.xz" ]
    ]
    ++ map (
      library:
      let
        name = builtins.elemAt library 0;
      in
      [
        "${name}Src"
        "${name}-${builtins.elemAt library 1}.tar.xz"
      ]
    ) libraries;

  # GCC's commit that has libcpp's configure look the archiver up.
  patch = "libcpp-configure-ar.patch";

  gcc10Root = "pkgs.gcc10";
  gccCxxRoot = "pkgs.gcc46-cxx";
  crtRoot = "pkgs.mingw-w64-crt";
  headersRoot = "pkgs.mingw-w64-headers";
  binutilsRoot = "pkgs.binutils";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    binutilsRoot
    headersRoot
    "pkgs.mingw-w64-dirent"
    "pkgs.gcc-core"
    crtRoot
    "pkgs.gcc46"
    gccCxxRoot
  ];
  roots = builtBefore ++ [
    gcc10Root
    "gcc10.hello-c"
    "gcc10.hello-cxx"
    "gcc10.stamps"
  ];

  added = g.addedBy builtBefore roots;
  gcc10 = g.derivationOf gcc10Root;
  outputNamed = name: map (drv: drv.env.out) (builtins.filter (drv: drv.name == name) added);
  preConfigure = g.linesOf "preConfigure" gcc10;
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetches is i686-windows";
      leaves = "the four leaves it adds are the archives of GCC, GMP, MPFR and MPC, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's files and its patch";
    };
    names =
      map (pair: builtins.elemAt pair 1) archives
      ++ [
        "gcc-${version}"
        "hello-c.sh"
        "hello-cxx.sh"
        "stamps.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "gcc10-hello-c"
          "gcc10-hello-cxx"
          "gcc10-stamps"
        ];
    leaves = map (pair: builtins.elemAt pair 1) archives;
    copied = [
      "config.site"
      "include"
      "setup.sh"
      patch
    ];
    texts = [ "write-text.kaem" ];
  }
  // {
    "gcc10 names its patch and its four archives where setup.sh and preConfigure read them, with gcc46-cxx and binutils as its build inputs" = {
      expr = [
        (map (pair: g.wordsOf (builtins.head pair) gcc10) archives)
        (g.wordsOf "buildInputs" gcc10)
        (g.wordsOf "patches" gcc10)
      ];
      expected = [
        (map (pair: outputNamed (builtins.elemAt pair 1)) archives)
        [
          (g.outputOf gccCxxRoot)
          (g.outputOf binutilsRoot)
        ]
        (g.sourcesNamed patch gcc10)
      ];
    };

    "gcc10's preConfigure moves GMP, MPFR and MPC to the directories GCC's configure builds them from" = {
      expr = builtins.filter (g.hasPrefix "mv ") preConfigure;
      expected = map (
        library: "mv ${builtins.elemAt library 0}-${builtins.elemAt library 1} ${builtins.elemAt library 0}"
      ) libraries;
    };

    "gcc10's flags name the target, the outputs of the headers, the runtime and binutils, and no sysroot" = {
      expr = g.flagsWith [
        "--target="
        "--with-headers"
        "--with-libs"
        "--with-sysroot"
        "--with-build-sysroot"
        "--with-native-system-header-dir"
        "--with-as="
        "--with-ld="
      ] gcc10;
      expected = [
        "--target=${target}"
        "--with-headers=${g.outputOf headersRoot}/include"
        "--with-libs=${g.outputOf crtRoot}/lib"
        "--with-as=${g.outputOf binutilsRoot}/bin/${target}-as.exe"
        "--with-ld=${g.outputOf binutilsRoot}/bin/${target}-ld.exe"
      ];
    };

    "gcc10 builds with gcc46-cxx's drivers and binutils' archiver and linker, by the target's names" = {
      expr = g.flagsWith [
        "CC="
        "CXX="
        "AR="
        "LD="
        "STRIP="
        "RANLIB="
      ] gcc10;
      expected = [
        "CC=${target}-gcc"
        "CXX=${target}-g++"
        "AR=${target}-ar"
        "LD=${target}-ld"
      ];
    };

    "gcc10 gives every link it makes --no-insert-timestamp, and LDFLAGS nothing else" = {
      expr = g.flagsWith [
        "LDFLAGS="
        "LDFLAGS_FOR_BUILD="
      ] gcc10;
      expected = [ "LDFLAGS=-Wl,--no-insert-timestamp" ];
    };

    "gcc10's compiler options carry no -g, and it gives make no flags" = {
      expr = [
        (g.flagsWith [
          "CFLAGS="
          "CXXFLAGS="
          "CFLAGS_FOR_TARGET="
          "CXXFLAGS_FOR_TARGET="
        ] gcc10)
        (g.wordsOf "makeFlags" gcc10)
      ];
      expected = [
        [
          "CFLAGS=-O1"
          "CXXFLAGS=-O1"
          "CFLAGS_FOR_TARGET=-O2"
          "CXXFLAGS_FOR_TARGET=-O0"
        ]
        [ ]
      ];
    };

    "gcc10 builds C and C++, static, with no registry lookup" = {
      expr = g.flagsWith [
        "--enable-languages="
        "--enable-shared"
        "--disable-shared"
        "--enable-win32-registry"
        "--disable-win32-registry"
      ] gcc10;
      expected = [
        "--enable-languages=c,c++"
        "--disable-shared"
        "--disable-win32-registry"
      ];
    };

    "gcc10 unsets the stdenv's C_INCLUDE_PATH, and nothing else, before configure" = {
      expr = builtins.filter (g.hasPrefix "unset ") preConfigure;
      expected = [ "unset C_INCLUDE_PATH" ];
    };

    "gcc10 builds all with NIX_BUILD_CORES jobs, installs with install-strip, whose strip keeps the zero time stamp ld writes, and strips libgcc's debugging information" = {
      expr = [
        (g.variable "buildPhase" gcc10)
        (g.linesOf "installPhase" gcc10)
        (g.variable "enableParallelBuilding" gcc10)
        (g.variable "enableParallelInstalling" gcc10)
      ];
      expected = [
        ""
        [
          "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${target}-strip -p' install-strip"
          "libgccDir=$out/lib/gcc/${target}/${version}"
          "${target}-strip -p --strip-debug \"$libgccDir/libgcc.a\" \"$libgccDir/libgcov.a\" \"$libgccDir/crtfastmath.o\""
        ]
        "1"
        "1"
      ];
    };
  }
)
