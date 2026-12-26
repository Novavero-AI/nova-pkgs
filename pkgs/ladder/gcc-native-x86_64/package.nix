# GCC 16.2.0 with C and C++ that runs on x86_64 Windows and writes
# x86_64-w64-mingw32: the compiler of the bootstrap stdenv and the package
# set's stdenv, which wrap its drivers.  gcc-x86_64 and binutils-x86_64 build
# it in the seed stdenv, and its assembler and linker are
# binutils-native-x86_64's.
#
# This is a Canadian cross, as binutils-native-x86_64 is: the stdenv's
# i686-pc-mingw32 is the build, and x86_64-w64-mingw32 is both the host and
# the target.  Such a build compiles libgcc and libstdc++ with the cross
# compiler it finds on PATH, gcc-x86_64, and not with the one it links.  They
# use what the compiler that builds them knows, so gcc-x86_64 has to be the
# same release.
#
# The build runs x86_64 programs, the new driver among them, and so does its
# configure, which runs the assembler and linker it is given.  x64 Windows
# runs them, and ARM64 Windows through its x64 emulator.
#
# GCC refuses --with-headers and --with-libs for a compiler whose host is its
# target.  So the install phase copies MinGW-w64's headers and runtime to
# x86_64-w64-mingw32/include and lib in the output, where the installed driver
# looks for them with no flag.
#
# The sources, the other flags and the rest of the build are gcc-x86_64's,
# whose recipe gives the reasons.  Its libgcc and libstdc++ are static too, so
# a program this compiler links imports no DLL of GCC's.
{
  seedStdenv,
  binutils,
  binutils-native-x86_64,
  binutils-x86_64,
  gcc-latest,
  gcc-x86_64,
  mingw-w64-crt-x86_64,
  mingw-w64-headers-x86_64,
}:
let
  pname = "gcc";
  inherit (builtins.parseDrvName gcc-latest.name) version;
  target = "x86_64-w64-mingw32";
  # The target of gcc-latest and binutils, the build machine's compilers
  # and tools.
  build = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  inherit (gcc-latest)
    src
    gmpSrc
    mpfrSrc
    mpcSrc
    preConfigure
    buildPhase
    ;

  buildInputs = [
    gcc-latest
    binutils
    gcc-x86_64
    binutils-x86_64
  ];

  # A compiler whose host is its target searches /usr/local/include, which on
  # Windows is that directory of the current drive.  The first patch takes it
  # out.  The second has a program call the C library for fmod and remainder of
  # a float and a double, whose x87 instructions Windows on ARM computes
  # wrongly.  MinGW-w64's fmodl and remainderl are those instructions too, so
  # they stay wrong there.  gcc-core-x86_64 and gcc-x86_64 go without the
  # patch: of what they compile, MinGW-w64's sinpi, cospi and tanpi alone call
  # either, and divide by 2, which the instructions get right.
  patches = [
    ./no-local-include-dir.patch
    ./fmod-from-the-c-library.patch
  ];

  # gcc-latest gives the reasons for the flag, and for setting this here and
  # not in configureFlags.
  WINDRES = "${target}-windres --use-temp-file";

  configureFlags = [
    "--host=${target}"
    "--target=${target}"
    # Where the build reads the target's headers.  GCC's limits.h goes on to
    # MinGW-w64's only if the build finds one there.  GCC joins the two paths,
    # and the store path has to come first: / joined to it would begin /C:,
    # which no program opens.  The installed compiler reads neither.
    "--with-build-sysroot=${mingw-w64-headers-x86_64}"
    "--with-native-system-header-dir=/include"
    "--with-as=${binutils-native-x86_64}/bin/as.exe"
    "--with-ld=${binutils-native-x86_64}/bin/ld.exe"
    "--with-gnu-as"
    "--with-gnu-ld"
    "--enable-languages=c,c++"
    "--enable-__cxa_atexit"
    "--enable-long-long"
    "--enable-threads=win32"
    "--disable-bootstrap"
    "--disable-dependency-tracking"
    "--disable-libatomic"
    "--disable-libgomp"
    "--disable-libitm"
    "--disable-libquadmath"
    "--disable-libsanitizer"
    "--disable-libssp"
    "--disable-libstdcxx-pch"
    "--disable-libvtv"
    "--disable-lto"
    "--disable-multilib"
    "--disable-nls"
    "--disable-plugin"
    "--disable-shared"
    "--disable-win32-registry"
    "--without-isl"
    "CC=${target}-gcc"
    "CXX=${target}-g++"
    "AR=${target}-ar"
    "LD=${target}-ld"
    # The build is not the host, so GCC takes the build machine's tools under
    # their bare names unless these name others.  PATH has no gcc, g++ or
    # ranlib, and its ar is busybox's applet.
    "CC_FOR_BUILD=${build}-gcc"
    "CXX_FOR_BUILD=${build}-g++"
    "AR_FOR_BUILD=${build}-ar"
    "RANLIB_FOR_BUILD=${build}-ranlib"
    "CFLAGS=-O2"
    "CXXFLAGS=-O2"
    "CFLAGS_FOR_TARGET=-O2"
    "CXXFLAGS_FOR_TARGET=-O2"
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  # What install-strip runs on each program.  It is in the environment, where
  # configure takes it, since install-strip takes none from make's command
  # line (gcc46-cxx says why, and what -p is for).
  STRIP = "${target}-strip -p";

  enableParallelBuilding = true;
  # As in gcc-latest, and then the headers and the runtime.  Their store paths
  # keep the builder's backslashes in a phase, so each is quoted: sh reads a
  # backslash outside quotes as an escape.
  installPhase = ''
    make ''${enableParallelInstalling:+-j$NIX_BUILD_CORES} install-strip
    libgccDir=$out/lib/gcc/${target}/${version}
    ${target}-strip -p --strip-debug "$libgccDir"/*.a "$libgccDir"/*.o
    rm -r "$out/libexec/gcc/${target}/${version}/install-tools" "$libgccDir/install-tools"
    rm -rf "$out/share/gcc-${version}/python" "$out/share/man" "$out/share/info"
    rm "$out/lib/libstdc++.a-gdb.py"
    rmdir "$out/share/gcc-${version}" "$out/share"
    mkdir -p "$out/${target}/include" "$out/${target}/lib"
    cp -r "${mingw-w64-headers-x86_64}/include/." "$out/${target}/include"
    cp -r "${mingw-w64-crt-x86_64}/lib/." "$out/${target}/lib"
  '';
}
// {
  inherit (gcc-latest) srcs;
}
