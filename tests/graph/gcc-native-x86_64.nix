# The native x86_64 GCC, read back as the build driver reads it: what
# gcc-native-x86_64 and tests/ladder/gcc-native-x86_64.nix's checks add to the
# closure of gcc-x86_64 and binutils-native-x86_64, which build it and
# assemble and link for it.  It fetches nothing: its four archives are
# gcc-latest's, so it adds no leaf, and it reads no input source but the
# stdenv's own files, what evaluation writes as text, and its patches, which
# take /usr/local/include out of its search and leave fmod and remainder to
# the C library.  Its configure is told
# x86_64-w64-mingw32 as the host and the target, where its target's headers
# are at build time, since a compiler whose host is its target takes no
# --with-headers or --with-libs, and which assembler and linker it runs, so
# each has to name the output of the derivation that builds it; the build
# runs gcc-x86_64's compilers and binutils-x86_64's tools for the host by the
# name of their target, and gcc-latest's and binutils' for the build machine
# by theirs.  It builds C and C++ with static libraries and the win32 thread
# model, its other flags are gcc-x86_64's, and its install copies the
# target's headers and runtime where the installed driver finds them.
#
# The patches' effects are checked by tests/ladder/gcc-native-x86_64.nix's
# hello-c, which counts the lines of the driver's -v that name
# /usr/local/include, and c-library, which asks for both functions.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  patches = [
    "no-local-include-dir.patch"
    "fmod-from-the-c-library.patch"
  ];
  target = "x86_64-w64-mingw32";

  # The target of gcc-latest and binutils, the build machine's compilers and
  # tools.
  buildTarget = "i686-w64-mingw32";
  version = "16.2.0";

  # The variables that name GCC's archive and the three it builds in its
  # tree.
  archiveVariables = [
    "src"
    "gmpSrc"
    "mpfrSrc"
    "mpcSrc"
  ];

  # What starts the flags that name the host, where the target's headers and
  # runtime come from, the assembler and linker, or a tool the build runs,
  # the flags in which the native and the cross GCC differ.
  hostAndToolPrefixes = [
    "--host="
    "--with-headers="
    "--with-libs="
    "--with-build-sysroot="
    "--with-native-system-header-dir="
    "--with-as="
    "--with-ld="
    "CC="
    "CXX="
    "AR="
    "LD="
    "CC_FOR_BUILD="
    "CXX_FOR_BUILD="
    "AR_FOR_BUILD="
    "RANLIB_FOR_BUILD="
  ];
  gccNativeRoot = "pkgs.gcc-native-x86_64";
  gccX8664Root = "pkgs.gcc-x86_64";
  gccLatestRoot = "pkgs.gcc-latest";
  headersRoot = "pkgs.mingw-w64-headers-x86_64";
  crtRoot = "pkgs.mingw-w64-crt-x86_64";
  binutilsRoot = "pkgs.binutils";
  binutilsX8664Root = "pkgs.binutils-x86_64";
  binutilsNativeRoot = "pkgs.binutils-native-x86_64";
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
    crtRoot
    gccX8664Root
    binutilsNativeRoot
  ];
  roots = builtBefore ++ [
    gccNativeRoot
    "gcc-native-x86_64.c-library"
    "gcc-native-x86_64.dll-exit"
    "gcc-native-x86_64.hello-c"
    "gcc-native-x86_64.hello-cxx"
    "gcc-native-x86_64.stamps"
  ];

  gccNative = g.derivationOf gccNativeRoot;
  gccCross = g.derivationOf gccX8664Root;
  gccLatest = g.derivationOf gccLatestRoot;
  preConfigure = g.linesOf "preConfigure" gccNative;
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
      leaves = "it adds no leaf, fetching nothing gcc-latest does not";
      copied = "it reads no input source but what evaluation writes as text, the stdenv's files and its patches";
    };
    names =
      [
        "c-library.sh"
        "dll-exit.sh"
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
          "gcc-native-x86_64-c-library"
          "gcc-native-x86_64-dll-exit"
          "gcc-native-x86_64-hello-c"
          "gcc-native-x86_64-hello-cxx"
          "gcc-native-x86_64-stamps"
        ];
    copied = [
      "config.site"
      "include"
      "setup.sh"
    ]
    ++ patches;
    texts = [ "write-text.kaem" ];
    once = true;
  }
  // {
    "gcc-native-x86_64 names gcc-latest's four archives where setup.sh and preConfigure read them, with gcc-latest, binutils, gcc-x86_64 and binutils-x86_64 as its build inputs and its patches" = {
      expr = [
        (map (name: g.wordsOf name gccNative) archiveVariables)
        (g.wordsOf "buildInputs" gccNative)
        (g.wordsOf "patches" gccNative)
      ];
      expected = [
        (map (name: g.wordsOf name gccLatest) archiveVariables)
        [
          (g.outputOf gccLatestRoot)
          (g.outputOf binutilsRoot)
          (g.outputOf gccX8664Root)
          (g.outputOf binutilsX8664Root)
        ]
        (builtins.concatMap (patch: g.sourcesNamed patch gccNative) patches)
      ];
    };

    "gcc-native-x86_64's preConfigure moves GMP, MPFR and MPC to the directories GCC's configure builds them from, and unsets the stdenv's C_INCLUDE_PATH" = {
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

    "gcc-native-x86_64's flags name x86_64-w64-mingw32 as its host and target, the current MinGW-w64's headers' output as the build sysroot with /include as their directory, binutils-native-x86_64's assembler and linker, and no sysroot and no headers or runtime to copy" = {
      expr = g.flagsWith [
        "--host="
        "--target="
        "--with-headers"
        "--with-libs"
        "--with-sysroot"
        "--with-build-sysroot"
        "--with-native-system-header-dir"
        "--with-gxx-include-dir"
        "--with-as="
        "--with-ld="
      ] gccNative;
      expected = [
        "--host=${target}"
        "--target=${target}"
        "--with-build-sysroot=${g.outputOf headersRoot}"
        "--with-native-system-header-dir=/include"
        "--with-as=${g.outputOf binutilsNativeRoot}/bin/as.exe"
        "--with-ld=${g.outputOf binutilsNativeRoot}/bin/ld.exe"
      ];
    };

    "gcc-native-x86_64 builds the host's programs with gcc-x86_64's drivers and binutils-x86_64's archiver, linker and resource compiler, and the build machine's with gcc-latest's drivers and binutils' archiver and ranlib, each by its target's name, the resource compiler named in the environment and run with --use-temp-file" = {
      expr = [
        (g.flagsWith [
          "CC="
          "CXX="
          "AR="
          "LD="
          "STRIP="
          "RANLIB="
          "WINDRES="
          "CC_FOR_BUILD="
          "CXX_FOR_BUILD="
          "AR_FOR_BUILD="
          "RANLIB_FOR_BUILD="
          "LD_FOR_BUILD="
          "NM_FOR_BUILD="
        ] gccNative)
        (g.variable "WINDRES" gccNative)
      ];
      expected = [
        [
          "CC=${target}-gcc"
          "CXX=${target}-g++"
          "AR=${target}-ar"
          "LD=${target}-ld"
          "CC_FOR_BUILD=${buildTarget}-gcc"
          "CXX_FOR_BUILD=${buildTarget}-g++"
          "AR_FOR_BUILD=${buildTarget}-ar"
          "RANLIB_FOR_BUILD=${buildTarget}-ranlib"
        ]
        "${target}-windres --use-temp-file"
      ];
    };

    "gcc-native-x86_64 gives every link it makes --no-insert-timestamp, and LDFLAGS nothing else" = {
      expr = g.flagsWith [
        "LDFLAGS="
        "LDFLAGS_FOR_BUILD="
        "LDFLAGS_FOR_TARGET="
      ] gccNative;
      expected = [ "LDFLAGS=-Wl,--no-insert-timestamp" ];
    };

    "gcc-native-x86_64's compiler options carry no -g, and it gives make no flags" = {
      expr = [
        (g.flagsWith [
          "CFLAGS="
          "CXXFLAGS="
          "CFLAGS_FOR_TARGET="
          "CXXFLAGS_FOR_TARGET="
          "CFLAGS_FOR_BUILD="
          "CXXFLAGS_FOR_BUILD="
        ] gccNative)
        (g.wordsOf "makeFlags" gccNative)
      ];
      expected = [
        [
          "CFLAGS=-O2"
          "CXXFLAGS=-O2"
          "CFLAGS_FOR_TARGET=-O2"
          "CXXFLAGS_FOR_TARGET=-O2"
        ]
        [ ]
      ];
    };

    "gcc-native-x86_64 builds C and C++, static, with the win32 thread model, no LTO and no registry lookup" = {
      expr = g.flagsWith [
        "--enable-languages="
        "--enable-shared"
        "--disable-shared"
        "--enable-threads"
        "--disable-threads"
        "--enable-lto"
        "--disable-lto"
        "--enable-win32-registry"
        "--disable-win32-registry"
      ] gccNative;
      expected = [
        "--enable-languages=c,c++"
        "--enable-threads=win32"
        "--disable-lto"
        "--disable-shared"
        "--disable-win32-registry"
      ];
    };

    "gcc-native-x86_64's other flags are gcc-x86_64's" = {
      expr = sharedFlags gccNative;
      expected = sharedFlags gccCross;
    };

    "gcc-native-x86_64 hands configure, through the environment, the host's strip with -p, which install-strip runs on each program and which keeps the zero time stamp ld writes" = {
      expr = g.variable "STRIP" gccNative;
      expected = "${target}-strip -p";
    };

    "gcc-native-x86_64 drops the configure arguments from the top-level Makefile, builds with NIX_BUILD_CORES jobs, installs with install-strip, strips libgcc's debugging information, removes what gcc-x86_64's install removes, and copies the current MinGW-w64's headers and the x86_64 runtime into its tool directory" = {
      expr = [
        (g.linesOf "buildPhase" gccNative)
        (g.linesOf "installPhase" gccNative)
        (g.variable "enableParallelBuilding" gccNative)
        (g.variable "enableParallelInstalling" gccNative)
      ];
      expected = [
        [
          "sed -e '/TOPLEVEL_CONFIGURE_ARGUMENTS=/d' -i Makefile"
          "make \${enableParallelBuilding:+-j$NIX_BUILD_CORES}"
        ]
        [
          "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} install-strip"
          "libgccDir=$out/lib/gcc/${target}/${version}"
          "${target}-strip -p --strip-debug \"$libgccDir\"/*.a \"$libgccDir\"/*.o"
          "rm -r \"$out/libexec/gcc/${target}/${version}/install-tools\" \"$libgccDir/install-tools\""
          "rm -rf \"$out/share/gcc-${version}/python\" \"$out/share/man\" \"$out/share/info\""
          "rm \"$out/lib/libstdc++.a-gdb.py\""
          "rmdir \"$out/share/gcc-${version}\" \"$out/share\""
          "mkdir -p \"$out/${target}/include\" \"$out/${target}/lib\""
          "cp -r \"${g.outputOf headersRoot}/include/.\" \"$out/${target}/include\""
          "cp -r \"${g.outputOf crtRoot}/lib/.\" \"$out/${target}/lib\""
        ]
        "1"
        "1"
      ];
    };
  }
)
