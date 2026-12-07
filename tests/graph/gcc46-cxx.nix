# The C++ rung, read back as the build driver reads it: what gcc46-cxx and
# tests/ladder/gcc46-cxx.nix's checks add to the closure of the rung before
# it, gcc46, which builds it.  The rung is full-source only if the one leaf
# it adds is GCC's g++ archive and it reads no input source but the stdenv's
# own files and what evaluation writes as text; the rest of GCC's tree is
# gcc-core's four archives, which the stdenv's setup.sh (src) and its
# preConfigure (the other three) unpack from the variables that name them.
# Its configure is told by flags where MinGW-w64's headers and runtime, the
# assembler and the linker are, and which compiler, archiver and linker the
# build runs, and its install which strip, so each has to name the output of
# the derivation that builds it, or the target's name binutils and gcc46
# install their programs under.  Every flag that sets a compiler's options
# leaves out the -g whose debugging information would name the build
# directory, and every link and strip is told to write no time stamp.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "i686-w64-mingw32";
  cxxArchive = "gcc-g++-4.6.4.tar.gz";
  gmpPatch = "gmp-bases-digits.patch";

  # The variables gcc-core names its archives and gmp's patch in, which
  # gcc46-cxx takes.
  coreArchives = [
    "src"
    "gmpSrc"
    "gmpPatch"
    "mpfrSrc"
    "mpcSrc"
  ];
  gccCxxRoot = "pkgs.gcc46-cxx";
  gccCoreRoot = "pkgs.gcc-core";
  gcc46Root = "pkgs.gcc46";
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
    gccCoreRoot
    crtRoot
    gcc46Root
  ];
  roots = builtBefore ++ [
    gccCxxRoot
    "gcc46-cxx.hello"
    "gcc46-cxx.stamps"
  ];

  added = g.addedBy builtBefore roots;
  gccCxx = g.derivationOf gccCxxRoot;
  gccCore = g.derivationOf gccCoreRoot;
  outputNamed = name: map (drv: drv.env.out) (builtins.filter (drv: drv.name == name) added);
  preConfigure = g.linesOf "preConfigure" gccCxx;
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is i686-windows";
      leaves = "the one leaf it adds is GCC's g++ archive, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's files and gmp's patch";
    };
    names =
      [
        cxxArchive
        "gcc-cxx-4.6.4"
        "hello.sh"
        "stamps.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "gcc46-cxx-hello"
          "gcc46-cxx-stamps"
        ];
    leaves = [ cxxArchive ];
    copied = [
      "config.site"
      gmpPatch
      "include"
      "setup.sh"
    ];
    texts = [ "write-text.kaem" ];
  }
  // {
    "gcc46-cxx names gcc-core's four archives, gcc-core's patch of gmp and the g++ archive where setup.sh and preConfigure read them, with gcc46 and binutils as its build inputs and no patch of GCC's own" = {
      expr = [
        (map (name: g.wordsOf name gccCxx) (coreArchives ++ [ "cxxSrc" ]))
        (g.wordsOf "buildInputs" gccCxx)
        (g.wordsOf "patches" gccCxx)
      ];
      expected = [
        (map (name: g.wordsOf name gccCore) coreArchives ++ [ (outputNamed cxxArchive) ])
        [
          (g.outputOf gcc46Root)
          (g.outputOf binutilsRoot)
        ]
        [ ]
      ];
    };

    "gcc46-cxx's flags name the target, the outputs of the headers, the runtime and binutils, and no sysroot" = {
      expr = g.flagsWith [
        "--target="
        "--with-headers"
        "--with-libs"
        "--with-sysroot"
        "--with-build-sysroot"
        "--with-as="
        "--with-ld="
      ] gccCxx;
      expected = [
        "--target=${target}"
        "--with-headers=${g.outputOf headersRoot}/include"
        "--with-libs=${g.outputOf crtRoot}/lib"
        "--with-as=${g.outputOf binutilsRoot}/bin/${target}-as.exe"
        "--with-ld=${g.outputOf binutilsRoot}/bin/${target}-ld.exe"
      ];
    };

    "gcc46-cxx builds with gcc46's driver and binutils' archiver and linker, by the target's names" = {
      expr = g.flagsWith [
        "CC="
        "AR="
        "LD="
        "STRIP="
        "CXX="
        "RANLIB="
      ] gccCxx;
      expected = [
        "CC=${target}-gcc"
        "AR=${target}-ar"
        "LD=${target}-ld"
      ];
    };

    "gcc46-cxx gives every link it makes --no-insert-timestamp, and LDFLAGS nothing else" = {
      expr = g.flagsWith [
        "LDFLAGS="
        "LDFLAGS_FOR_BUILD="
      ] gccCxx;
      expected = [ "LDFLAGS=-Wl,--no-insert-timestamp" ];
    };

    "gcc46-cxx's compiler options carry no -g, and libgcc's debugging flags are -g0" = {
      expr = [
        (g.flagsWith [
          "CFLAGS="
          "CXXFLAGS="
          "CFLAGS_FOR_TARGET="
          "CXXFLAGS_FOR_TARGET="
        ] gccCxx)
        (g.wordsOf "makeFlags" gccCxx)
      ];
      expected = [
        [
          "CFLAGS=-O1"
          "CXXFLAGS=-O1"
          "CFLAGS_FOR_TARGET=-O0"
          "CXXFLAGS_FOR_TARGET=-O0"
        ]
        [ "LIBGCC2_DEBUG_CFLAGS=-g0" ]
      ];
    };

    "gcc46-cxx builds C and C++, static, with no registry lookup" = {
      expr = g.flagsWith [
        "--enable-languages="
        "--enable-shared"
        "--disable-shared"
        "--enable-win32-registry"
        "--disable-win32-registry"
      ] gccCxx;
      expected = [
        "--enable-languages=c,c++"
        "--disable-shared"
        "--disable-win32-registry"
      ];
    };

    "gcc46-cxx patches gmp's source with gmp's patch once preConfigure has unpacked it" = {
      expr = g.take 3 (g.dropWhile (line: line != "tar xf \"$gmpSrc\"") preConfigure);
      expected = [
        "tar xf \"$gmpSrc\""
        "mv gmp-4.3.2 gmp"
        "(cd gmp && patch -p1 -i \"$gmpPatch\")"
      ];
    };

    "gcc46-cxx unsets the stdenv's C_INCLUDE_PATH, and nothing else, before configure" = {
      expr = builtins.filter (g.hasPrefix "unset ") preConfigure;
      expected = [ "unset C_INCLUDE_PATH" ];
    };

    "gcc46-cxx builds all with NIX_BUILD_CORES jobs and installs with install-strip, whose strip keeps the zero time stamp ld writes" = {
      expr = map (name: g.variable name gccCxx) [
        "buildPhase"
        "installPhase"
        "enableParallelBuilding"
        "enableParallelInstalling"
      ];
      expected = [
        ""
        "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} $makeFlags 'STRIP=${target}-strip -p' install-strip"
        "1"
        "1"
      ];
    };
  }
)
