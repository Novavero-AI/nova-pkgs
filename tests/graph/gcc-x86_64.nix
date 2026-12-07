# The x86_64 GCC, read back as the build driver reads it: what gcc-x86_64 and
# tests/ladder/gcc-x86_64.nix's checks add to the closure of gcc-latest,
# binutils-x86_64 and the x86_64 MinGW-w64 runtime, which build it.  It
# fetches nothing: its four archives are gcc-latest's, so it adds no leaf, and
# it reads no input source but the stdenv's own files and what evaluation
# writes as text.  Its configure is told by flags where its target's headers
# and runtime, the assembler and the linker are, and which compilers,
# archiver, linker and resource compiler the build runs, so each has to name
# the output of the derivation that builds it, or the target's name binutils
# and gcc-latest install their programs under.  It builds C and C++ with
# static libraries and the win32 thread model; no compiler option carries -g,
# libgcc's own -g is stripped after the install, every link and strip is told
# to write no time stamp, and the build leaves the configure arguments, which
# name store paths, out of the compiler.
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
  gccRoot = "pkgs.gcc-x86_64";
  gccLatestRoot = "pkgs.gcc-latest";
  headersRoot = "pkgs.mingw-w64-headers-latest";
  crtRoot = "pkgs.mingw-w64-crt-x86_64";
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
    crtRoot
  ];
  roots = builtBefore ++ [
    gccRoot
    "gcc-x86_64.hello-c"
    "gcc-x86_64.hello-cxx"
    "gcc-x86_64.stamps"
  ];

  gcc = g.derivationOf gccRoot;
  gccLatest = g.derivationOf gccLatestRoot;
  preConfigure = g.linesOf "preConfigure" gcc;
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
        "${target}-gcc-${version}"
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
          "gcc-x86_64-hello-c"
          "gcc-x86_64-hello-cxx"
          "gcc-x86_64-stamps"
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
    "gcc-x86_64 names gcc-latest's four archives where setup.sh and preConfigure read them, with gcc-latest, binutils and binutils-x86_64 as its build inputs and no patch" = {
      expr = [
        (map (name: g.wordsOf name gcc) archiveVariables)
        (g.wordsOf "buildInputs" gcc)
        (g.wordsOf "patches" gcc)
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

    "gcc-x86_64's preConfigure moves GMP, MPFR and MPC to the directories GCC's configure builds them from, and unsets the stdenv's C_INCLUDE_PATH" = {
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

    "gcc-x86_64's flags name the target, the outputs of the current MinGW-w64's headers, of the x86_64 runtime and of binutils-x86_64, and no sysroot" = {
      expr = g.flagsWith [
        "--target="
        "--with-headers"
        "--with-libs"
        "--with-sysroot"
        "--with-build-sysroot"
        "--with-native-system-header-dir"
        "--with-as="
        "--with-ld="
      ] gcc;
      expected = [
        "--target=${target}"
        "--with-headers=${g.outputOf headersRoot}/include"
        "--with-libs=${g.outputOf crtRoot}/lib"
        "--with-as=${g.outputOf binutilsX8664Root}/bin/${target}-as.exe"
        "--with-ld=${g.outputOf binutilsX8664Root}/bin/${target}-ld.exe"
      ];
    };

    "gcc-x86_64 builds with gcc-latest's drivers and binutils' archiver, linker and resource compiler, by their target's names, the resource compiler named in the environment and run with --use-temp-file" = {
      expr = [
        (g.flagsWith [
          "CC="
          "CXX="
          "AR="
          "LD="
          "STRIP="
          "RANLIB="
          "WINDRES="
        ] gcc)
        (g.variable "WINDRES" gcc)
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

    "gcc-x86_64 gives every link it makes --no-insert-timestamp, and LDFLAGS nothing else" = {
      expr = g.flagsWith [
        "LDFLAGS="
        "LDFLAGS_FOR_BUILD="
        "LDFLAGS_FOR_TARGET="
      ] gcc;
      expected = [ "LDFLAGS=-Wl,--no-insert-timestamp" ];
    };

    "gcc-x86_64's compiler options carry no -g, and it gives make no flags" = {
      expr = [
        (g.flagsWith [
          "CFLAGS="
          "CXXFLAGS="
          "CFLAGS_FOR_TARGET="
          "CXXFLAGS_FOR_TARGET="
        ] gcc)
        (g.wordsOf "makeFlags" gcc)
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

    "gcc-x86_64 builds C and C++, static, with the win32 thread model, no LTO and no registry lookup" = {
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
      ] gcc;
      expected = [
        "--enable-languages=c,c++"
        "--enable-threads=win32"
        "--disable-lto"
        "--disable-shared"
        "--disable-win32-registry"
      ];
    };

    "gcc-x86_64 drops the configure arguments from the top-level Makefile, builds with NIX_BUILD_CORES jobs, installs with install-strip, whose strip keeps the zero time stamp ld writes, strips libgcc's debugging information with the target's strip, and removes what gcc-latest's install removes" = {
      expr = [
        (g.linesOf "buildPhase" gcc)
        (g.linesOf "installPhase" gcc)
        (g.variable "enableParallelBuilding" gcc)
        (g.variable "enableParallelInstalling" gcc)
      ];
      expected = [
        [
          "sed -e '/TOPLEVEL_CONFIGURE_ARGUMENTS=/d' -i Makefile"
          "make \${enableParallelBuilding:+-j$NIX_BUILD_CORES}"
        ]
        [
          "make \${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${host}-strip -p' install-strip"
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
