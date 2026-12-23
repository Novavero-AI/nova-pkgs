# buildRustPackage { pname, version, src, cargoHash }: a Rust program, built
# by cargo build --release in the stdenv, against the crates the Cargo.lock
# in src names, which are fetched before the build and which cargo, run
# --frozen, takes from the store.  The output's bin holds each program the
# package builds, with its debugging information and symbol table stripped.
#
# cargoHash is the one hash of all the crates (./fetch-cargo-crates.nix); an
# empty one makes the build stop and say it.  A package whose source has no
# lock, or whose lock lies beside its default.nix, passes cargoLock =
# { lockFile = ./Cargo.lock; } instead, and each crate is fetched at the
# checksum the lock records (./import-cargo-lock.nix).
#
# buildNoDefaultFeatures and buildFeatures choose the cargo features, and
# systemDlls names DLLs of Windows that the program imports and the stdenv's
# list of them lacks.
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
{
  stdenv,
  rustc,
  cargo,
  libgccEh,
  importCargoLock,
  fetchCargoCrates,
  binutils-native-x86_64,
  gcc-native-x86_64,
  mingw-w64-pthreads,
}:
{
  pname,
  version,
  src,
  cargoHash ? null,
  cargoLock ? null,
  systemDlls ? [ ],
  buildNoDefaultFeatures ? false,
  buildFeatures ? [ ],
}:
let
  cargoDeps =
    if (cargoHash == null) == (cargoLock == null) then
      throw "buildRustPackage: ${pname} needs exactly one of cargoHash or cargoLock"
    else if cargoHash != null then
      fetchCargoCrates {
        inherit version src;
        hash = cargoHash;
      }
    else
      importCargoLock cargoLock;

  # The features cargo builds the package with: its default ones, unless
  # buildNoDefaultFeatures, and buildFeatures.
  featureFlags =
    (if buildNoDefaultFeatures then " --no-default-features" else "")
    + (
      if buildFeatures == [ ] then
        ""
      else
        " --features ${builtins.concatStringsSep "," buildFeatures}"
    );

  package = stdenv.mkDerivation {
    name = "${pname}-${version}";

    inherit src cargoDeps;

    buildInputs = [
      rustc
      cargo
    ];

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

    # The resource compiler winresource runs for a program that embeds an
    # icon or version information, which reads WINDRES and AR, and starts it
    # as a process: cc's windres.exe by its path, since the WINDRES the
    # stdenv sets names it as a command, which cargo does not look up in cc's
    # bin.  The build phase exports it, since mkDerivation sets WINDRES.
    windres = "${stdenv.cc}/bin/windres.exe";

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
        echo "the source's Cargo.lock is not the one its crates were fetched by: update cargoHash, or the file cargoLock names" >&2
        exit 1
      }
      export CARGO_HOME="$NIX_BUILD_TOP/cargo-home"
      export WINDRES="$windres"
      export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS="$linkFlags --remap-path-prefix=$NIX_BUILD_TOP=/build"
      cargo build --frozen --release --jobs "$NIX_BUILD_CORES"${featureFlags}
    '';

    # strip -p keeps the zero time stamp the link wrote, as the ladder's own
    # install steps do, so a program carries no time of the build.  --strip-all
    # drops the symbol table with the debugging information: Windows does not
    # read it, and it is a third of a large Rust program.
    #
    # The DLLs each program imports are printed, so that a build the fixup
    # stops at one DLL it cannot find shows them all, and systemDlls, the
    # DLLs of Windows' own a program imports that the stdenv's list of them
    # (bundle-dlls.sh) does not name, joins that list.
    inherit systemDlls;
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp target/release/*.exe "$prefix/bin"
      "$STRIP" -p --strip-all "$prefix"/bin/*.exe
      for program in "$prefix"/bin/*.exe; do
        echo "imports of ''${program##*/}:" $("$OBJDUMP" -p "$program" | sed -n 's/.*DLL Name: //p' | tr -d '\r')
      done
      windowsSystemDlls+="$systemDlls "
    '';
  };
in
package // { srcs = package.srcs ++ cargoDeps.srcs; }
