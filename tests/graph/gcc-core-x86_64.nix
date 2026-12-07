# The x86_64 GCC core, read back as the build driver reads it: what
# gcc-core-x86_64 and tests/ladder/gcc-core-x86_64.nix's checks add to the
# closure of gcc-latest, binutils-x86_64 and the current MinGW-w64's headers,
# which build it.  It fetches nothing: its four archives are gcc-latest's,
# which setup.sh and preConfigure unpack from the variables that name them, so
# it adds no leaf, and it reads no input source but the stdenv's own files
# and what evaluation writes as text.  Its configure is told by flags where
# the headers, the assembler and the linker are, and which compilers,
# archiver, linker and resource compiler the build runs, so each has to name
# the output of the derivation that builds it, or the target's name binutils
# and gcc-latest install their programs under.  The compiler is C alone, with
# a static, single-threaded libgcc, which is what compiling the runtime needs;
# no compiler option carries -g, every link and strip is told to write no
# time stamp, and the build leaves the configure arguments, which name store
# paths, out of the compiler.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "x86_64-w64-mingw32";

  # The target of the compiler and tools the build runs.
  host = "i686-w64-mingw32";
  version = "16.2.0";

  # The variables that name GCC's archive and the three it builds in its
  # tree.
  archiveVariables = [
    "src"
    "gmpSrc"
    "mpfrSrc"
    "mpcSrc"
  ];
  gccCoreRoot = "pkgs.gcc-core-x86_64";
  gccLatestRoot = "pkgs.gcc-latest";
  headersRoot = "pkgs.mingw-w64-headers-latest";
  binutilsRoot = "pkgs.binutils";
  binutilsX8664Root = "pkgs.binutils-x86_64";
  builtBefore = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
    "pkgs.seedStdenv.applets"
    binutilsRoot
    gccLatestRoot
    headersRoot
    binutilsX8664Root
  ];
  roots = builtBefore ++ [
    gccCoreRoot
    "gcc-core-x86_64.link"
    "gcc-core-x86_64.stamps"
  ];

  gccCore = g.derivationOf gccCoreRoot;
  gccLatest = g.derivationOf gccLatestRoot;
  preConfigure = g.linesOf "preConfigure" gccCore;
in
runTests (
  g.rung {
    before = builtBefore;
    inherit roots;
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetches is i686-windows";
      leaves = "it adds no leaf, fetching nothing gcc-latest does not";
      copied = "it reads no input source but what evaluation writes as text and the stdenv's files";
    };
    names =
      [
        "${target}-gcc-core-${version}"
        "link.sh"
        "stamps.sh"
      ]
      ++ builtins.concatMap
        (name: [
          name
          "${name}-builder"
        ])
        [
          "gcc-core-x86_64-link"
          "gcc-core-x86_64-stamps"
        ];
    copied = [
      "config.site"
      "include"
      "setup.sh"
    ];
    texts = [ "write-text.kaem" ];
    once = true;
  }
  // {
    "gcc-core-x86_64 names gcc-latest's four archives where setup.sh and preConfigure read them, with gcc-latest, binutils and binutils-x86_64 as its build inputs and no patch" = {
      expr = [
        (map (name: g.wordsOf name gccCore) archiveVariables)
        (g.wordsOf "buildInputs" gccCore)
        (g.wordsOf "patches" gccCore)
      ];
      expected = [
        (map (name: g.wordsOf name gccLatest) archiveVariables)
        [
          (g.outputOf gccLatestRoot)
          (g.outputOf binutilsRoot)
          (g.outputOf binutilsX8664Root)
        ]
        [ ]
      ];
    };

    "gcc-core-x86_64's preConfigure moves GMP, MPFR and MPC to the directories GCC's configure builds them from, and unsets the stdenv's C_INCLUDE_PATH" = {
      expr = [
        (builtins.filter (g.hasPrefix "mv ") preConfigure)
        (builtins.filter (g.hasPrefix "unset ") preConfigure)
      ];
      expected = [
        [
          "mv gmp-6.3.0 gmp"
          "mv mpfr-4.2.2 mpfr"
          "mv mpc-1.3.1 mpc"
        ]
        [ "unset C_INCLUDE_PATH" ]
      ];
    };

    "gcc-core-x86_64's flags name the target, the outputs of the current MinGW-w64's headers and of binutils-x86_64, and no sysroot" = {
      expr = g.flagsWith [
        "--target="
        "--with-headers"
        "--with-libs"
        "--with-sysroot"
        "--with-build-sysroot"
        "--with-native-system-header-dir"
        "--with-as="
        "--with-ld="
      ] gccCore;
      expected = [
        "--target=${target}"
        "--with-headers=${g.outputOf headersRoot}/include"
        "--with-as=${g.outputOf binutilsX8664Root}/bin/${target}-as.exe"
        "--with-ld=${g.outputOf binutilsX8664Root}/bin/${target}-ld.exe"
      ];
    };

    "gcc-core-x86_64 builds with gcc-latest's drivers and binutils' archiver, linker and resource compiler, by their target's names, the resource compiler named in the environment and run with --use-temp-file" = {
      expr = [
        (g.flagsWith [
          "CC="
          "CXX="
          "AR="
          "LD="
          "STRIP="
          "RANLIB="
          "WINDRES="
        ] gccCore)
        (g.variable "WINDRES" gccCore)
      ];
      expected = [
        [
          "CC=${host}-gcc"
          "CXX=${host}-g++"
          "AR=${host}-ar"
          "LD=${host}-ld"
        ]
        "${host}-windres --use-temp-file"
      ];
    };

    "gcc-core-x86_64 gives every link it makes --no-insert-timestamp, and LDFLAGS nothing else" = {
      expr = g.flagsWith [
        "LDFLAGS="
        "LDFLAGS_FOR_BUILD="
        "LDFLAGS_FOR_TARGET="
      ] gccCore;
      expected = [ "LDFLAGS=-Wl,--no-insert-timestamp" ];
    };

    "gcc-core-x86_64's compiler options carry no -g, and it gives make no flags" = {
      expr = [
        (g.flagsWith [
          "CFLAGS="
          "CXXFLAGS="
          "CFLAGS_FOR_TARGET="
          "CXXFLAGS_FOR_TARGET="
        ] gccCore)
        (g.wordsOf "makeFlags" gccCore)
      ];
      expected = [
        [
          "CFLAGS=-O2"
          "CXXFLAGS=-O2"
          "CFLAGS_FOR_TARGET=-O2"
        ]
        [ ]
      ];
    };

    "gcc-core-x86_64 builds C alone, static and single-threaded, with no registry lookup" = {
      expr = g.flagsWith [
        "--enable-languages="
        "--enable-shared"
        "--disable-shared"
        "--enable-threads"
        "--disable-threads"
        "--enable-win32-registry"
        "--disable-win32-registry"
      ] gccCore;
      expected = [
        "--enable-languages=c"
        "--disable-shared"
        "--disable-threads"
        "--disable-win32-registry"
      ];
    };

    "gcc-core-x86_64 drops the configure arguments from the top-level Makefile, builds the compiler and libgcc with NIX_BUILD_CORES jobs, installs them stripped of debugging information and time stamps, and removes what gcc-latest's install removes and the directory that leaves empty" = {
      expr = [
        (g.linesOf "buildPhase" gccCore)
        (g.linesOf "installPhase" gccCore)
        (g.variable "enableParallelBuilding" gccCore)
        (g.variable "enableParallelInstalling" gccCore)
      ];
      expected = [
        [
          "sed -e '/TOPLEVEL_CONFIGURE_ARGUMENTS=/d' -i Makefile"
          "make \${enableParallelBuilding:+-j$NIX_BUILD_CORES} all-gcc all-target-libgcc"
        ]
        [
          "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${host}-strip -p' install-strip-gcc install-strip-target-libgcc"
          "libgccDir=$out/lib/gcc/${target}/${version}"
          "${target}-strip -p --strip-debug \"$libgccDir\"/*.a \"$libgccDir\"/*.o"
          "rm -r \"$out/libexec/gcc/${target}/${version}/install-tools\" \"$libgccDir/install-tools\""
          "rm -r \"$out/share/man\" \"$out/share/info\""
          "rmdir \"$out/share\""
        ]
        "1"
        "1"
      ];
    };
  }
)
