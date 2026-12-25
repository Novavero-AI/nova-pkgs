# GCC 16.2.0 with C and C++ for x86_64-w64-mingw32, running on i686 Windows,
# built by gcc-latest and binutils in the seed stdenv, against the newest
# MinGW-w64 headers and the runtime gcc-core-x86_64 compiled.  It finishes the
# cross toolchain, which builds binutils-native-x86_64 and gcc-native-x86_64.
#
# The build is gcc-latest's for the other target, and gcc-latest gives the
# reasons.  The target's assembler and linker are binutils-x86_64's, and so
# are its other tools, which the build finds on PATH by the target's name.
#
# The flags follow those nixpkgs gives its MinGW-w64 cross compiler, less
# shared libraries, LTO, plugins, the target libraries besides libgcc and
# libstdc++, and what needs a library the ladder has not.  So the build ID,
# gcov, the analyzer and libstdc++'s visibility and ABI are configure's
# defaults, and not gcc-latest's.  Exceptions are SEH, the x86_64 target's.
{
  seedStdenv,
  binutils,
  binutils-x86_64,
  gcc-latest,
  mingw-w64-crt-x86_64,
  mingw-w64-headers-x86_64,
}:
let
  pname = "gcc";
  inherit (builtins.parseDrvName gcc-latest.name) version;
  target = "x86_64-w64-mingw32";
  # The target of the compiler and tools the build runs.
  host = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${target}-${pname}-${version}";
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
    binutils-x86_64
  ];

  # gcc-latest gives the reasons for the flag, and for setting this here and
  # not in configureFlags.
  WINDRES = "${host}-windres --use-temp-file";

  configureFlags = [
    "--target=${target}"
    "--with-headers=${mingw-w64-headers-x86_64}/include"
    "--with-libs=${mingw-w64-crt-x86_64}/lib"
    "--with-as=${binutils-x86_64}/bin/${target}-as.exe"
    "--with-ld=${binutils-x86_64}/bin/${target}-ld.exe"
    "--with-gnu-as"
    "--with-gnu-ld"
    "--enable-languages=c,c++"
    "--enable-__cxa_atexit"
    "--enable-long-long"
    # The target's default, on the Windows API alone.  The posix and mcf
    # models each need a thread library first.  libstdc++ has std::thread
    # under this one, since mingw-w64-headers-x86_64 names Windows 10.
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
    "CC=${host}-gcc"
    "CXX=${host}-g++"
    "AR=${host}-ar"
    "LD=${host}-ld"
    # configure's levels, without the -g it adds.
    "CFLAGS=-O2"
    "CXXFLAGS=-O2"
    "CFLAGS_FOR_TARGET=-O2"
    "CXXFLAGS_FOR_TARGET=-O2"
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  enableParallelBuilding = true;
  # As in gcc-latest, with the target's strip for libgcc.
  installPhase = ''
    make ''${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${host}-strip -p' install-strip
    libgccDir=$out/lib/gcc/${target}/${version}
    ${target}-strip -p --strip-debug "$libgccDir"/*.a "$libgccDir"/*.o
    rm -r "$out/libexec/gcc/${target}/${version}/install-tools" "$libgccDir/install-tools"
    rm -rf "$out/share/gcc-${version}/python" "$out/share/man" "$out/share/info"
    rm "$out/${target}/lib/libstdc++.a-gdb.py"
    rmdir "$out/share/gcc-${version}" "$out/share"
  '';
}
// {
  inherit (gcc-latest) srcs;
}
