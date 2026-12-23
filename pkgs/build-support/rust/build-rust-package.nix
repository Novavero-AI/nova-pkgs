# buildRustPackage { pname, version, src, cargoLock }: a Rust program, built
# by cargo build --release in the stdenv, against the crates cargoLock
# names ({ lockFile = ./Cargo.lock; }, see ./import-cargo-lock.nix), which
# are fetched before the build and which cargo, run --frozen, takes from the
# store.  The output's bin holds each program the package builds, with its
# debugging information stripped.
#
# Each of these may be given too, with the name and the meaning nixpkgs'
# buildRustPackage gives it:
#
#   nativeBuildInputs     tools a build script runs, such as pkg-config
#   buildInputs           libraries the program links, which pkg-config, the
#                         cc crate and the linker find
#   buildFeatures         the features cargo builds with (--features)
#   buildNoDefaultFeatures
#                         leaves the default features out
#                         (--no-default-features)
#   doCheck               runs cargo test --release with the same features
#                         before installing.  It is off unless asked for,
#                         where nixpkgs has it on, so that a recipe that does
#                         not name it builds without running tests.
#
# rustc compiles and links for x86_64-pc-windows-gnu, and links with the
# ladder's GCC and binutils instead of the toolchain upstream builds with:
#
#   the linker                  gcc-native-x86_64's gcc.exe, by its path
#   -C link-self-contained=no   the C runtime and import libraries are the
#                               ladder's MinGW-w64, not the copies Rust ships
#   -C dlltool=                 binutils-native-x86_64's, which rustc runs
#                               for a raw-dylib import and which finds the
#                               assembler beside itself
#   -C link-arg=-Wl,--no-insert-timestamp
#                               a program carries no time stamp, as the
#                               stdenv's own links carry none
#   -C link-arg=-Wl,--enable-dllpath-section
#                               a slot for a path in each imported DLL
#                               name, which the fixup fills with the DLL's
#                               store path, as for the stdenv's own links:
#                               rustc runs gcc.exe itself, so the stdenv's
#                               compiler wrapper, which passes the flag to
#                               every other link, never sees this one
#   -L native=                  libgcc_eh.a (./libgcc-eh.nix) and the
#                               libpthread.a that rustc's link line names
#
# Cargo is given no --target, so it applies the linker and the flags, which
# are named for the target triple, to the build scripts and procedural macros
# it compiles for the machine it runs on as well as to the program.  They are
# the environment's, not a .cargo/config.toml, which cargo looks for up the
# build's directories.
#
# cargo reads the .cargo/config.toml of every directory above the one it
# runs in, and a Windows build has no filesystem of its own to keep the
# store's directories from holding one, so the build refuses when a directory
# above the build's has one (./ancestor-cargo-config.sh).
#
# The vendored crates sit in the build directory, and cargo gives rustc
# their sources by that absolute path, so a panic message from a crate's
# code would name it: --remap-path-prefix rewrites the prefix to /build.
# cargo gives the workspace's own sources relative to its root.
#
# rustc runs gcc.exe itself, so the search paths the stdenv hands its own
# compiler and linker on LDFLAGS and CPPFLAGS (dependency-flags.sh) do not
# reach rustc or the cc crate.  A build with buildInputs passes each of them
# on: the lib directories to rustc, where a library linked by its name is
# looked for, and the include directories to the cc crate's compilers, since
# older releases of the crate do not read CPPFLAGS.  The fixup writes the
# store path of each DLL the program imports from them, so it runs without
# PATH.  A test program runs before the fixup, and finds the DLLs on PATH,
# where the stdenv puts each input's bin.
#
# cargo test builds the programs anew, with whatever features the
# dev-dependencies turn on, over the ones cargo build left, so the check
# phase keeps those and puts them back to be installed.
{
  lib,
  stdenv,
  rustc,
  cargo,
  libgccEh,
  importCargoLock,
  binutils-native-x86_64,
  gcc-native-x86_64,
  mingw-w64-pthreads,
}:
{
  pname,
  version,
  src,
  cargoLock,
  buildInputs ? [ ],
  nativeBuildInputs ? [ ],
  buildFeatures ? [ ],
  buildNoDefaultFeatures ? false,
  doCheck ? false,
}:
let
  cargoDeps = importCargoLock cargoLock;

  # The features, as words after a cargo command.
  featureFlags =
    (if buildNoDefaultFeatures then " --no-default-features" else "")
    + (
      if buildFeatures == [ ] then
        ""
      else
        " --features=${lib.escapeShellArg (builtins.concatStringsSep "," buildFeatures)}"
    );

  # What buildInputs adds to the build phase.  The words of LDFLAGS are each
  # -L and a directory.
  dependencySearch = if buildInputs == [ ] then "" else ''
    for flag in ''${LDFLAGS-}; do
      nativeSearch+=" -L native=''${flag#-L}"
    done
    CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS+="''${nativeSearch-}"
    export CFLAGS_x86_64_pc_windows_gnu+=" ''${CPPFLAGS-}"
    export CXXFLAGS_x86_64_pc_windows_gnu="''${CPPFLAGS-}"
  '';

  # What nativeBuildInputs adds to the build phase: what a cmake that a build
  # script runs needs, which cmake's setup hook gives the stdenv's own builds
  # as flags.  The cmake crate, given no generator, asks for MSYS Makefiles,
  # which spell a path /C/..., as only MSYS's programs read it.  cmake takes
  # an archiver from no variable of the environment, and the ar it finds on
  # PATH is busybox's, so a toolchain file names binutils'.
  toolEnvironment = if nativeBuildInputs == [ ] then "" else ''
    export CMAKE_GENERATOR="Unix Makefiles"
    export CMAKE_TOOLCHAIN_FILE="$NIX_BUILD_TOP/toolchain.cmake"
    printf 'set(%s "%s" CACHE FILEPATH "")\n' CMAKE_AR "$AR" CMAKE_RANLIB "$RANLIB" > "$CMAKE_TOOLCHAIN_FILE"
  '';

  # rustdoc links each documentation test itself, and takes its flags from
  # RUSTDOCFLAGS.
  check = {
    inherit doCheck;

    checkPhase = ''
      mkdir "$NIX_BUILD_TOP/programs"
      cp target/release/*.exe "$NIX_BUILD_TOP/programs"
      export RUSTDOCFLAGS="$linkFlags''${nativeSearch-}"
      cargo test --frozen --release --jobs "$NIX_BUILD_CORES"${featureFlags}
      rm target/release/*.exe
      cp "$NIX_BUILD_TOP"/programs/*.exe target/release
    '';
  };

  # An attribute a build does not use is left out of its derivation, so that
  # the option's presence here changes no store path.
  attributes = {
    name = "${pname}-${version}";

    inherit src cargoDeps;

    buildInputs = [
      rustc
      cargo
    ]
    ++ buildInputs;

    dontConfigure = true;

    ancestorCheck = ./ancestor-cargo-config.sh;

    CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER = "${gcc-native-x86_64}/bin/gcc.exe";

    # The C and C++ compilers and the archiver the cc crate runs for a crate
    # that compiles C or C++, as crates that wrap a C library do: the
    # ladder's drivers by their paths, with -std=gnu17 for C as the stdenv's
    # gcc gives it (cc-wrapper.sh says why).  The cc crate reads each name
    # with the target triple after it.
    CC_x86_64_pc_windows_gnu = "${gcc-native-x86_64}/bin/gcc.exe";
    CXX_x86_64_pc_windows_gnu = "${gcc-native-x86_64}/bin/g++.exe";
    AR_x86_64_pc_windows_gnu = "${binutils-native-x86_64}/bin/ar.exe";
    CFLAGS_x86_64_pc_windows_gnu = "-std=gnu17";

    # The flags that name store paths, which the build phase adds the one
    # flag that names the build directory to.  They are not called RUSTFLAGS
    # in any case: a name that differs from it only in case is that variable
    # on Windows, whose environment folds case, and cargo reads it before
    # the target's flags.
    linkFlags = builtins.concatStringsSep " " [
      "-C link-self-contained=no"
      "-C dlltool=${binutils-native-x86_64}/bin/dlltool.exe"
      "-C link-arg=-Wl,--no-insert-timestamp"
      "-C link-arg=-Wl,--enable-dllpath-section"
      "-L native=${libgccEh}/lib"
      "-L native=${mingw-w64-pthreads}/lib"
    ];

    buildPhase = ''
      sh "$ancestorCheck" "$NIX_BUILD_TOP" || exit 1
      cp -r "$cargoDeps/cargo-vendor-dir" "$cargoDeps/.cargo" "$NIX_BUILD_TOP"
      cmp "$cargoDeps/Cargo.lock" Cargo.lock || {
        echo "the source's Cargo.lock is not the one cargoLock names" >&2
        exit 1
      }
      export CARGO_HOME="$NIX_BUILD_TOP/cargo-home"
      export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS="$linkFlags --remap-path-prefix=$NIX_BUILD_TOP=/build"
      ${toolEnvironment}${dependencySearch}cargo build --frozen --release --jobs "$NIX_BUILD_CORES"${featureFlags}
    '';

    # strip -p keeps the zero time stamp the link wrote, as the ladder's own
    # install steps do, so a program carries no time of the build.
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp target/release/*.exe "$prefix/bin"
      "$STRIP" -p --strip-debug "$prefix"/bin/*.exe
    '';
  };

  package = stdenv.mkDerivation (
    attributes
    // (if nativeBuildInputs == [ ] then { } else { inherit nativeBuildInputs; })
    // (if doCheck then check else { })
  );
in
package // { srcs = package.srcs ++ cargoDeps.srcs; }
