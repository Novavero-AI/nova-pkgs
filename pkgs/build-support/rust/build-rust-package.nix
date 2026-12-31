# buildRustPackage { pname, version, src, cargoLock }: a Rust program, built
# by cargo build --release in the stdenv, against the crates cargoLock
# names ({ lockFile = ./Cargo.lock; }, see ./import-cargo-lock.nix), which
# are fetched before the build and which cargo, run --frozen, takes from the
# store.  The output's bin holds each program the package builds, with its
# debugging information stripped.  The package has version as an attribute of
# its own, which stays out of its derivation.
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
#   meta                  the package's description, homepage and so on, an
#                         attribute of its own like version
#   auditable             builds with cargo auditable, which links into each
#                         program a list of the crates it depends on, as
#                         compressed JSON in a section named .dep-v0, and
#                         fails if a program has no such section.  The
#                         output's share/cargo-auditable/NAME.dep-v0 holds
#                         the bytes of that section of bin/NAME.exe, so a
#                         tool can read the list without the program.  cargo
#                         auditable makes the list from the features of the
#                         program's own crate, so a crate that only a feature
#                         set elsewhere turns on can be missing from it.  On
#                         unless turned off.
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
# cargo builds the vendored crates where they are, in the store.  A copy in
# the build directory would sit under a longer path, and Windows opens one of
# 259 characters at most where long paths are not enabled.  A build script has
# to write to OUT_DIR alone, as cargo asks of it: its crate's directory is part
# of a store path that other builds read.  Windows refuses a change to a file
# there, but a new file only where the build runs under an account that may not
# write to the store.
#
# rustc is given a vendored source by its absolute path, and a crate's C
# compiler may be, so a panic message of the crate's Rust code, or __FILE__ in
# its C code, would name the store: --remap-path-prefix and gcc's
# -ffile-prefix-map rewrite that prefix to /build/vendor, and the build
# directory, which generated sources sit under, to /build.  cargo gives the
# workspace's own sources relative to its root.
#
# Neither flag rewrites a string, and env!("CARGO_MANIFEST_DIR") in a crate is
# one, the crate's directory in the store.  The hash in it would make the
# program refer to the vendor directory, and keep the sources of every crate
# with it, so the install phase writes e's over that hash.
#
# rustc runs gcc.exe itself, so the search paths the stdenv hands its own
# compiler and linker on LDFLAGS and CPPFLAGS (dependency-flags.sh) do not
# reach rustc or the cc crate.  The build phase passes each of them on: the
# lib directories to rustc, where a library linked by its name is looked for,
# and the include directories to the cc crate's compilers, since older
# releases of the crate do not read CPPFLAGS.  The fixup writes the store path
# of each DLL the program imports from buildInputs, so it runs without PATH.
# A test program runs before the fixup, and finds the DLLs on PATH, where the
# stdenv puts each input's bin.
#
# winpthreads is an input of every build, for its pthread.h and sched.h: the
# MinGW that Rust's own Windows GNU toolchain comes with has them, so crates
# that compile C include them without saying so.  The stdenv does not give
# them to every package, since a configure script that finds pthread.h builds
# a package on winpthreads where it would have used Windows' own threads.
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
  cargo-auditable,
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
  auditable ? true,
  meta ? { },
}:
let
  cargoDeps = importCargoLock cargoLock;

  # The tests run under cargo auditable too, since cargo compiles the
  # workspace's crates anew where the program that wraps rustc changes.
  cargoCommand = if auditable then "cargo auditable" else "cargo";

  # The install phase writes each program's list to a file of its own.  cargo
  # auditable says nothing where it leaves a program's list out, and objcopy
  # writes an empty file for a section the program does not have.
  writeLists = if !auditable then "" else ''
    mkdir -p "$prefix/share/cargo-auditable"
    for program in "$prefix"/bin/*.exe; do
      list=$prefix/share/cargo-auditable/$(basename "$program" .exe).dep-v0
      objcopy -O binary --only-section=.dep-v0 "$program" "$list"
      [[ -s $list ]] || {
        echo "''${program##*/} has no list of its crates from cargo auditable; auditable = false builds without the list" >&2
        exit 1
      }
    done
  '';

  # The features, as words after a cargo command.
  featureFlags =
    (if buildNoDefaultFeatures then " --no-default-features" else "")
    + (
      if buildFeatures == [ ] then
        ""
      else
        " --features=${lib.escapeShellArg (builtins.concatStringsSep "," buildFeatures)}"
    );

  # What nativeBuildInputs adds to the build phase.  The generator is that of a
  # cmake that a build script runs, which cmake's setup hook gives the stdenv's
  # own builds as a flag.  The cmake crate, given none, asks for MSYS Makefiles,
  # which spell a path /C/..., as only MSYS's programs read it.  The openssl-src
  # crate, with which openssl-sys builds OpenSSL for its vendored feature, spells
  # paths so too, and needs MSYS's perl.  With OPENSSL_NO_VENDOR, openssl-sys
  # looks for the set's openssl whatever its features.
  toolEnvironment = if nativeBuildInputs == [ ] then "" else ''
    export CMAKE_GENERATOR="Unix Makefiles" OPENSSL_NO_VENDOR=1
  '';

  # rustdoc links each documentation test itself, and takes its flags from
  # RUSTDOCFLAGS.
  check = {
    inherit doCheck;

    checkPhase = ''
      mkdir "$NIX_BUILD_TOP/programs"
      cp target/release/*.exe "$NIX_BUILD_TOP/programs"
      export RUSTDOCFLAGS="$linkFlags$nativeSearch"
      ${cargoCommand} test --frozen --release --jobs "$NIX_BUILD_CORES"${featureFlags}
      rm target/release/*.exe
      cp "$NIX_BUILD_TOP"/programs/*.exe target/release
    '';
  };

  # An attribute a build does not use is left out of its derivation, so that
  # the option's presence here changes no store path.
  attributes = {
    name = "${pname}-${version}";

    inherit src cargoDeps meta;
    passthru = { inherit version; };

    buildInputs = [
      rustc
      cargo
      mingw-w64-pthreads
    ]
    ++ (if auditable then [ cargo-auditable ] else [ ])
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
      bash "$ancestorCheck" "$NIX_BUILD_TOP" || exit 1
      # Spelled with no backslash, which a shell that reads the flags below
      # takes for an escape: a configure script's, or the one make runs for a
      # crate that builds with cmake.
      cargoDeps=''${cargoDeps//\\//}
      # The paths of the C compilers and the archiver are read by such a shell too.
      respellPaths CC_x86_64_pc_windows_gnu CXX_x86_64_pc_windows_gnu AR_x86_64_pc_windows_gnu
      cp -r "$cargoDeps/.cargo" "$NIX_BUILD_TOP"
      cmp "$cargoDeps/Cargo.lock" Cargo.lock || {
        echo "the source's Cargo.lock is not the one cargoLock names" >&2
        exit 1
      }
      export CARGO_HOME="$NIX_BUILD_TOP/cargo-home"
      export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS="$linkFlags --remap-path-prefix=$NIX_BUILD_TOP=/build --remap-path-prefix=$cargoDeps=/build/vendor"
      # The words of LDFLAGS are each -L and a directory.
      nativeSearch=
      for flag in $LDFLAGS; do
        nativeSearch+=" -L native=''${flag#-L}"
      done
      CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS+="$nativeSearch"
      prefixMaps="-ffile-prefix-map=$NIX_BUILD_TOP=/build -ffile-prefix-map=$cargoDeps=/build/vendor"
      export CFLAGS_x86_64_pc_windows_gnu+=" $CPPFLAGS $prefixMaps"
      export CXXFLAGS_x86_64_pc_windows_gnu="$CPPFLAGS $prefixMaps"
      ${toolEnvironment}${cargoCommand} build --frozen --release --jobs "$NIX_BUILD_CORES"${featureFlags}
    '';

    # sed -b keeps the CR of each CR LF, which busybox-w32's sed drops without
    # it.  strip comes after, since it writes the image's checksum anew, and its
    # -p keeps the zero time stamp the link wrote, as the ladder's own install
    # steps do, so a program carries no time of the build.
    #
    # The two --strip-symbol patterns are for the import library rustc makes
    # for a crate's raw-dylib imports.  rustc makes it in a temporary
    # directory, named rustc and six random characters, and gives dlltool the
    # whole path, which dlltool puts into the names of two symbols.  With
    # them, the program would differ from one build to the next.  The symbols
    # of functions stay, since a backtrace reads its names from them.
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp target/release/*.exe "$prefix/bin"
      vendorHash=''${cargoDeps##*[/\\]}
      vendorHash=''${vendorHash%%-*}
      for program in "$prefix"/bin/*.exe; do
        if grep -qF "$vendorHash" "$program"; then
          sed -b -i "s/$vendorHash/''${vendorHash//?/e}/g" "$program"
        fi
      done
      "$STRIP" -p --strip-debug --wildcard \
        --strip-symbol='*_rustc??????_*_lib' \
        --strip-symbol='*_rustc??????_*_lib_iname' \
        "$prefix"/bin/*.exe
    ''
    + writeLists;
  };

  package = stdenv.mkDerivation (
    attributes
    // (if nativeBuildInputs == [ ] then { } else { inherit nativeBuildInputs; })
    // (if doCheck then check else { })
  );
in
package // { srcs = package.srcs ++ cargoDeps.srcs; }
