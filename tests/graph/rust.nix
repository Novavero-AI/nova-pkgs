# The Rust toolchain, read back as the build driver reads it: what rustc,
# cargo, libgcc_eh.a, winpthreads, the vendored crates and
# tests/ladder/rust.nix's checks add to the closure of the tools and the
# stdenv they are built with.  The leaves it adds are the archives of rustc,
# rust-std and cargo and the crates the checks' lock names, each fetched
# fixed-output at the hash its upstream publishes, and it reads no input
# source but the two builder scripts and config.site every package made with
# the stdenv has, the vendor script, the checks' workspace and their lock,
# and what evaluation writes as text.  The checks are built by cargo with the
# ladder's GCC as the linker and with flags that name the ladder's dlltool,
# libgcc_eh.a and libpthread.a, in no variable that Windows folds into
# RUSTFLAGS.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  target = "x86_64-w64-mingw32";
  rustcName = "rustc-bin-1.100.1";
  cargoName = "cargo-bin-1.100.1";
  libgccEhName = "libgcc-eh-16.2.0";
  pthreadsName = "mingw-w64-pthreads-14.0.0";
  vendorName = "vendor";
  checksName = "rust-checks-0.0.0";
  rustcArchive = "rustc-1.100.1-x86_64-pc-windows-gnu.tar.gz";
  standardArchive = "rust-std-1.100.1-x86_64-pc-windows-gnu.tar.gz";
  cargoArchive = "cargo-1.100.1-x86_64-pc-windows-gnu.tar.gz";
  # Each crate the checks' lock names, in the lock's order, with the SHA-256
  # of its archive that the lock records, which crates.io's index states as
  # the crate's cksum.
  crates = [
    {
      name = "cc";
      version = "1.2.0";
      checksum = "1aeb932158bd710538c73702db6945cb68a8fb08c519e6e12706b94263b36db8";
    }
    {
      name = "itoa";
      version = "1.0.19";
      checksum = "3bd1574e617a9a6c1f8f8181bd7e841e1f20e4277607ef28945765188d6284d4";
    }
    {
      name = "shlex";
      version = "1.3.0";
      checksum = "0fda2ff0d084019ba4d7c6f371c95d8fd75ce3524c3cb8fb653a3023f6323e64";
    }
  ];
  crateDirectory = crate: "${crate.name}-${crate.version}";
  crateArchive = crate: "crate-${crateDirectory crate}.tar.gz";
  distribution = "https://static.rust-lang.org/dist/2026-11-27/";

  # Each archive with the URL it is fetched from and the hash its derivation
  # fixes: for each toolchain archive the SRI form of the SHA-256 that
  # upstream's manifest publishes, and for each crate the hex SHA-256 its
  # lock entry records.
  archives = [
    [
      rustcArchive
      "${distribution}${rustcArchive}"
      "sha256-PoSwQbW3aHXUMziiy5lc8+H99vMEuSS07nURzsKd9/0="
    ]
    [
      standardArchive
      "${distribution}${standardArchive}"
      "sha256-SZI8PzJLKuxj5b/A2if3yEgbB+oIgU6was5GjlrVWRU="
    ]
    [
      cargoArchive
      "${distribution}${cargoArchive}"
      "sha256-HHt1HtQMdENYvszAnNA3ZjzMJaNRwD7Rq0wZ3v1P7PY="
    ]
  ]
  ++ map (crate: [
    (crateArchive crate)
    "https://static.crates.io/crates/${crate.name}/${crate.version}/download"
    crate.checksum
  ]) crates;

  busyboxRoot = "pkgs.busybox-w32";
  gnumakeRoot = "pkgs.gnumake";
  appletsRoot = "pkgs.seedStdenv.applets";
  binutilsNativeRoot = "pkgs.binutils-native-x86_64";
  gccNativeRoot = "pkgs.gcc-native-x86_64";
  wrappersRoot = "pkgs.stdenv.cc";
  stdenvRoot = "pkgs.stdenv";
  dllpathRoot = "pkgs.dllpath";
  headersRoot = "pkgs.mingw-w64-headers-latest";
  checksRoot = "rust.checks";
  toolRoots = [
    busyboxRoot
    gnumakeRoot
    appletsRoot
    binutilsNativeRoot
    gccNativeRoot
    wrappersRoot
    stdenvRoot
    dllpathRoot
    headersRoot
  ];

  # The checks' own closure, in which the toolchain's derivations are those
  # that forbid substitutes; the package set's are not among them.
  added = g.addedBy toolRoots [ checksRoot ];
  named =
    name:
    let
      found = builtins.filter (drv: drv.name == name) added;
    in
    if found == [ ] then
      throw "graph: no derivation named ${name} among those the Rust checks add"
    else
      builtins.head found;
  outputNamed = name: (named name).env.out;
  checks = named checksName;

  gcc = g.outputOf gccNativeRoot;
  binutils = g.outputOf binutilsNativeRoot;
  busybox = "${g.outputOf busyboxRoot}/bin/busybox.exe";

  # The script a derivation's builder runs: the second argument, after
  # busybox's applet name, sh.
  scriptOf = drv: if builtins.length drv.args == 2 then builtins.elemAt drv.args 1 else null;

  upper =
    builtins.replaceStrings
      (builtins.genList (index: builtins.substring index 1 "abcdefghijklmnopqrstuvwxyz") 26)
      (builtins.genList (index: builtins.substring index 1 "ABCDEFGHIJKLMNOPQRSTUVWXYZ") 26);
in
runTests {
  "derivations added" = {
    expr = g.namesOf added;
    expected = g.sorted (
      map (archive: builtins.head archive) archives
      ++ [
        rustcName
        cargoName
        libgccEhName
        pthreadsName
        vendorName
        checksName
      ]
    );
  };

  "every derivation it adds but the fetches is x86_64-windows" = {
    expr = g.offPlatform "x86_64-windows" added;
    expected = [ ];
  };

  "the leaves it adds are the archives of rustc, rust-std and cargo and the crates the lock names, each fetched fixed-output from upstream at its published hash" = {
    expr = [
      (g.normalised (
        map (drv: [
          drv.name
          (g.variable "url" drv)
          (g.variable "outputHash" drv)
        ]) (builtins.filter g.isLeaf added)
      ))
      (builtins.all (drv: g.isFetch drv && g.isFixedOutput drv) (builtins.filter g.isLeaf added))
    ];
    expected = [
      (g.normalised archives)
      true
    ];
  };

  # The scripts bash runs as every package's builder and the config.site every
  # package's configure reads, the vendor script, the script that looks for a
  # cargo configuration above the build's directory, the checks' workspace and
  # the lock the vendored crates are those of.
  "it reads no input source but what evaluation writes as text, the builder scripts and config.site of a package made with the stdenv, the vendor script, the checks' workspace and their lock" = {
    expr = {
      copied = g.copiedSourcesOnce added;
      written = g.writtenSources added;
    };
    expected = {
      copied = g.sorted [
        "Cargo.lock"
        "ancestor-cargo-config.sh"
        "config.site"
        "default-builder.sh"
        "rust-checks"
        "source-stdenv.sh"
        "vendor.sh"
      ];
      written = [ "libgcc-eh.sh" ];
    };
  };

  "rustc unpacks its archive and takes rust-std's as the standard library, and cargo unpacks its archive" = {
    expr = [
      (g.variable "src" (named rustcName))
      (g.variable "standardLibrary" (named rustcName))
      (g.variable "src" (named cargoName))
    ];
    expected = [
      (outputNamed rustcArchive)
      (outputNamed standardArchive)
      (outputNamed cargoArchive)
    ];
  };

  "libgcc_eh.a is four members of gcc-native-x86_64's libgcc.a, archived by binutils-native-x86_64's ar under busybox's sh, with no stdenv" = {
    expr =
      let
        drv = named libgccEhName;
      in
      [
        (g.wordsOf "members" drv)
        (g.variable "libgcc" drv)
        (g.variable "ar" drv)
        drv.builder
        drv.system
      ];
    expected = [
      [
        "unwind-seh.o"
        "unwind-sjlj.o"
        "unwind-c.o"
        "gthr-win32-thread.o"
      ]
      "${gcc}/lib/gcc/${target}/16.2.0/libgcc.a"
      "${binutils}/bin/ar.exe"
      busybox
      "x86_64-windows"
    ];
  };

  "winpthreads is built static, from the archive mingw-w64-headers-latest fetches, in that archive's winpthreads directory, whose COPYING is the license its output carries" = {
    expr =
      let
        drv = named pthreadsName;
      in
      [
        (g.wordsOf "configureFlags" drv)
        (g.variable "preConfigure" drv)
        (g.variable "licenseDirectory" drv)
        (g.variable "src" drv)
      ];
    expected = [
      [
        "--disable-shared"
        "--enable-static"
        "--disable-dependency-tracking"
      ]
      "cd mingw-w64-libraries/winpthreads"
      "mingw-w64-libraries/winpthreads"
      (g.variable "src" (g.derivationOf headersRoot))
    ];
  };

  "the vendor derivation of the checks' lock has each crate's archive, directory and checksum, in the lock's order, as a list passed as a file, and runs vendor.sh under busybox's sh" = {
    expr =
      let
        drv = named vendorName;
      in
      [
        (drv.env ? crates)
        (g.variable "crates" drv)
        (g.variable "passAsFile" drv)
        drv.builder
        (g.sourceName (builtins.baseNameOf (scriptOf drv)))
      ];
    expected = [
      true
      (builtins.concatStringsSep "" (
        map (crate: "${outputNamed (crateArchive crate)} ${crateDirectory crate} ${crate.checksum}\n") crates
      ))
      "crates"
      busybox
      "vendor.sh"
    ];
  };

  "the checks build with rustc and cargo, take their crates from vendor and link with gcc-native-x86_64's gcc.exe" = {
    expr = map (name: g.variable name checks) [
      "buildInputs"
      "cargoDeps"
      "CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER"
    ];
    expected = [
      "${outputNamed rustcName} ${outputNamed cargoName} ${outputNamed pthreadsName}"
      (outputNamed vendorName)
      "${gcc}/bin/gcc.exe"
    ];
  };

  # A copy of the crates in the build directory has longer paths than the
  # store's, past what Windows opens for a crate whose own are long.
  "the checks copy no crate, only the cargo configuration that names them where they are" = {
    expr = builtins.filter (line: g.hasPrefix "cp " line && g.hasInfix "cargoDeps" line) (
      g.linesOf "buildPhase" checks
    );
    expected = [ "cp -r \"$cargoDeps/.cargo\" \"$NIX_BUILD_TOP\"" ];
  };

  "the C and the C++ compiler are given the flags that rewrite the build directory and the crates' store path, which has no backslash for a shell to drop" = {
    expr = builtins.filter (
      line:
      builtins.any (prefix: g.hasPrefix prefix line) [
        "cargoDeps="
        "prefixMaps="
        "export CFLAGS"
        "export CXXFLAGS"
      ]
    ) (g.linesOf "buildPhase" checks);
    expected = [
      "cargoDeps=\${cargoDeps//\\\\//}"
      "prefixMaps=\"-ffile-prefix-map=$NIX_BUILD_TOP=/build -ffile-prefix-map=$cargoDeps=/build/vendor\""
      "export CFLAGS_x86_64_pc_windows_gnu+=\" $CPPFLAGS $prefixMaps\""
      "export CXXFLAGS_x86_64_pc_windows_gnu=\"$CPPFLAGS $prefixMaps\""
    ];
  };

  "the cc crate runs gcc-native-x86_64's gcc.exe and g++.exe, compiling C at -std=gnu17, and binutils-native-x86_64's ar.exe" = {
    expr = map (name: g.variable name checks) [
      "CC_x86_64_pc_windows_gnu"
      "CXX_x86_64_pc_windows_gnu"
      "AR_x86_64_pc_windows_gnu"
      "CFLAGS_x86_64_pc_windows_gnu"
    ];
    expected = [
      "${gcc}/bin/gcc.exe"
      "${gcc}/bin/g++.exe"
      "${binutils}/bin/ar.exe"
      "-std=gnu17"
    ];
  };

  "their flags use the ladder's C runtime and not Rust's, name binutils-native-x86_64's dlltool, write no time stamp, reserve the .dllpath slots and search the directories of libgcc_eh.a and libpthread.a" = {
    expr = g.variable "linkFlags" checks;
    expected = builtins.concatStringsSep " " [
      "-C link-self-contained=no"
      "-C dlltool=${binutils}/bin/dlltool.exe"
      "-C link-arg=-Wl,--no-insert-timestamp"
      "-C link-arg=-Wl,--enable-dllpath-section"
      "-L native=${outputNamed libgccEhName}/lib"
      "-L native=${outputNamed pthreadsName}/lib"
    ];
  };

  "no variable of the checks is RUSTFLAGS in any case, which Windows folds into one name and cargo reads before the target's flags" = {
    expr = builtins.filter (name: upper name == "RUSTFLAGS") (builtins.attrNames checks.env);
    expected = [ ];
  };

  "the checks refuse a build with a cargo configuration file above its directory, by running ancestor-cargo-config.sh on the build directory first of all" = {
    expr = [
      (g.sourceName (builtins.baseNameOf (g.variable "ancestorCheck" checks)))
      (builtins.head (g.linesOf "buildPhase" checks))
    ];
    expected = [
      "ancestor-cargo-config.sh"
      "sh \"$ancestorCheck\" \"$NIX_BUILD_TOP\" || exit 1"
    ];
  };

  "the checks build frozen to their lock in the release profile, with the build directory remapped to /build, and install their programs with the vendor directory's hash overwritten and the debugging information stripped" = {
    expr = [
      (builtins.filter (line: g.hasPrefix "cargo build" line || g.hasPrefix "export CARGO_TARGET" line) (
        g.linesOf "buildPhase" checks
      ))
      (g.linesOf "installPhase" checks)
    ];
    expected = [
      [
        "export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS=\"$linkFlags --remap-path-prefix=$NIX_BUILD_TOP=/build --remap-path-prefix=$cargoDeps=/build/vendor\""
        "cargo build --frozen --release --jobs \"$NIX_BUILD_CORES\""
      ]
      [
        "mkdir -p \"$prefix/bin\""
        "cp target/release/*.exe \"$prefix/bin\""
        "vendorHash=\${cargoDeps##*[/\\\\]}"
        "vendorHash=\${vendorHash%%-*}"
        "for program in \"$prefix\"/bin/*.exe; do"
        "if grep -qF \"$vendorHash\" \"$program\"; then"
        "sed -b -i \"s/$vendorHash/\${vendorHash//?/e}/g\" \"$program\""
        "fi"
        "done"
        "\"$STRIP\" -p --strip-debug \"$prefix\"/bin/*.exe"
      ]
    ];
  };
}
