# The GCC 16 rung, read back as the build driver reads it: what gcc-latest and
# tests/ladder/gcc-latest.nix's checks add to the closure of the rungs before
# it, gcc10, which builds it, and the current MinGW-w64, its target's headers
# and runtime.  The rung is full-source only if the three leaves it adds are
# the archives of GCC, GMP and MPC, MPFR's being gcc10's, and it reads no
# input source but the stdenv's own files and what evaluation writes as text;
# the stdenv's setup.sh unpacks GCC's (src) and preConfigure the other three,
# into the directories of GCC's tree its configure builds them from.  Its
# configure is told by flags where MinGW-w64's headers and runtime, the
# assembler and the linker are, and which compilers, archiver and linker the
# build runs, and its install which strip, so each has to name the output of
# the derivation that builds it, or the target's name binutils and gcc10
# install their programs under.  Every flag that sets a compiler's options
# leaves out the -g whose debugging information would name the build
# directory, libgcc's own -g is stripped after the install, every link and
# strip is told to write no time stamp, and the build leaves the configure
# arguments, which name store paths, out of the compiler.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "i686-w64-mingw32";
  version = "16.2.0";

  # GMP, MPFR and MPC, each with the release of it the rung builds in GCC's
  # tree and the compression of its archive.
  libraries = [
    [ "gmp" "6.3.0" "xz" ]
    [ "mpfr" "4.2.2" "xz" ]
    [ "mpc" "1.3.1" "gz" ]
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
        "${name}-${builtins.elemAt library 1}.tar.${builtins.elemAt library 2}"
      ]
    ) libraries;

  gccLatestRoot = "pkgs.gcc-latest";
  gcc10Root = "pkgs.gcc10";
  crtRoot = "pkgs.mingw-w64-crt-latest";
  headersRoot = "pkgs.mingw-w64-headers-latest";
  binutilsRoot = "pkgs.binutils";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    binutilsRoot
    gcc10Root
    headersRoot
    crtRoot
  ];
  roots = builtBefore ++ [
    gccLatestRoot
    "gcc-latest.hello-c"
    "gcc-latest.hello-cxx"
    "gcc-latest.stamps"
  ];

  # The archives the rung fetches: MPFR's is gcc10's.
  fetched = map (pair: builtins.elemAt pair 1) (
    builtins.filter (pair: builtins.head pair != "mpfrSrc") archives
  );

  gccLatest = g.derivationOf gccLatestRoot;
  outputNamed =
    name: map (drv: drv.env.out) (builtins.filter (drv: drv.name == name) (g.needed roots));
  preConfigure = g.linesOf "preConfigure" gccLatest;
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetches is i686-windows";
      leaves = "the three leaves it adds are the archives of GCC, GMP and MPC, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text and the stdenv's files";
    };
    names =
      fetched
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
          "gcc-latest-hello-c"
          "gcc-latest-hello-cxx"
          "gcc-latest-stamps"
        ];
    leaves = fetched;
    copied = [
      "config.site"
      "include"
      "setup.sh"
    ];
    texts = [ "write-text.kaem" ];
    once = true;
  }
  // {
    "gcc-latest names its four archives where setup.sh and preConfigure read them, with gcc10 and binutils as its build inputs and no patch" = {
      expr = [
        (map (pair: g.wordsOf (builtins.head pair) gccLatest) archives)
        (g.wordsOf "buildInputs" gccLatest)
        (g.wordsOf "patches" gccLatest)
      ];
      expected = [
        (map (pair: outputNamed (builtins.elemAt pair 1)) archives)
        [
          (g.outputOf gcc10Root)
          (g.outputOf binutilsRoot)
        ]
        [ ]
      ];
    };

    "gcc-latest's preConfigure moves GMP, MPFR and MPC to the directories GCC's configure builds them from" = {
      expr = builtins.filter (g.hasPrefix "mv ") preConfigure;
      expected = map (
        library: "mv ${builtins.elemAt library 0}-${builtins.elemAt library 1} ${builtins.elemAt library 0}"
      ) libraries;
    };

    "gcc-latest's flags name the target, the outputs of the current MinGW-w64's headers and runtime and of binutils, and no sysroot" = {
      expr = g.flagsWith [
        "--target="
        "--with-headers"
        "--with-libs"
        "--with-sysroot"
        "--with-build-sysroot"
        "--with-native-system-header-dir"
        "--with-as="
        "--with-ld="
      ] gccLatest;
      expected = [
        "--target=${target}"
        "--with-headers=${g.outputOf headersRoot}/include"
        "--with-libs=${g.outputOf crtRoot}/lib"
        "--with-as=${g.outputOf binutilsRoot}/bin/${target}-as.exe"
        "--with-ld=${g.outputOf binutilsRoot}/bin/${target}-ld.exe"
      ];
    };

    "gcc-latest builds with gcc10's drivers and binutils' archiver, linker and resource compiler, by the target's names, the resource compiler named in the environment and run with --use-temp-file" = {
      expr = [
        (g.flagsWith [
          "CC="
          "CXX="
          "AR="
          "LD="
          "STRIP="
          "RANLIB="
          "WINDRES="
        ] gccLatest)
        (g.variable "WINDRES" gccLatest)
      ];
      expected = [
        [
          "CC=${target}-gcc"
          "CXX=${target}-g++"
          "AR=${target}-ar"
          "LD=${target}-ld"
        ]
        "${target}-windres --use-temp-file"
      ];
    };

    "gcc-latest gives every link it makes --no-insert-timestamp, and LDFLAGS nothing else" = {
      expr = g.flagsWith [
        "LDFLAGS="
        "LDFLAGS_FOR_BUILD="
      ] gccLatest;
      expected = [ "LDFLAGS=-Wl,--no-insert-timestamp" ];
    };

    "gcc-latest's compiler options carry no -g, and it gives make no flags" = {
      expr = [
        (g.flagsWith [
          "CFLAGS="
          "CXXFLAGS="
          "CFLAGS_FOR_TARGET="
          "CXXFLAGS_FOR_TARGET="
        ] gccLatest)
        (g.wordsOf "makeFlags" gccLatest)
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

    "gcc-latest builds C and C++, static, with a build ID on every link, no default PIE and no registry lookup" = {
      expr = g.flagsWith [
        "--enable-languages="
        "--enable-linker-build-id"
        "--enable-default-pie"
        "--enable-shared"
        "--disable-shared"
        "--enable-win32-registry"
        "--disable-win32-registry"
      ] gccLatest;
      expected = [
        "--enable-languages=c,c++"
        "--enable-linker-build-id"
        "--disable-shared"
        "--disable-win32-registry"
      ];
    };

    "gcc-latest unsets the stdenv's C_INCLUDE_PATH, and nothing else, before configure" = {
      expr = builtins.filter (g.hasPrefix "unset ") preConfigure;
      expected = [ "unset C_INCLUDE_PATH" ];
    };

    "gcc-latest drops the configure arguments from the top-level Makefile, builds with NIX_BUILD_CORES jobs, installs with install-strip, whose strip keeps the zero time stamp ld writes, strips libgcc's debugging information, removes what ng.nix removes and libstdc++'s gdb script, and removes the directories that leaves empty" = {
      expr = [
        (g.linesOf "buildPhase" gccLatest)
        (g.linesOf "installPhase" gccLatest)
        (g.variable "enableParallelBuilding" gccLatest)
        (g.variable "enableParallelInstalling" gccLatest)
      ];
      expected = [
        [
          "sed -e '/TOPLEVEL_CONFIGURE_ARGUMENTS=/d' -i Makefile"
          "make \${enableParallelBuilding:+-j$NIX_BUILD_CORES}"
        ]
        [
          "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${target}-strip -p' install-strip"
          "libgccDir=$out/lib/gcc/${target}/${version}"
          "${target}-strip -p --strip-debug \"$libgccDir\"/*.a \"$libgccDir\"/*.o"
          "rm -r \"$out/libexec/gcc/${target}/${version}/install-tools\" \"$libgccDir/install-tools\""
          "rm -rf \"$out/share/gcc-${version}/python\" \"$out/share/man\" \"$out/share/info\""
          "rm \"$out/${target}/lib/libstdc++.a-gdb.py\""
          "rmdir \"$out/share/gcc-${version}\" \"$out/share\""
        ]
        "1"
        "1"
      ];
    };
  }
)
