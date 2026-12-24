# GCC 16.2.0 with C and C++ for i686-w64-mingw32, built by gcc10 and binutils
# in the seed stdenv, against the newest MinGW-w64 headers and the runtime
# gcc10 compiled.  GCC 16 needs a C++14 compiler, which gcc10 is.  It builds
# the x86_64 cross toolchain, and compiles what the native x86_64 rungs run on
# the build machine.
#
# The build is gcc10's: a cross compiler, built beside its source, with the
# paths of binutils' assembler and linker compiled in, MinGW-w64's headers and
# runtime copied into its output, libgcc at -O2, and libgcc and libstdc++
# static.  The thread model is win32 and exceptions are SJLJ, as there.
# gcc10, gcc46-cxx and gcc-core give the reasons.
#
# binutils can stay at 2.41.  GCC's configure tests the assembler for each
# feature, and GCC does without one it lacks.
{
  seedStdenv,
  fetchurl,
  binutils,
  gcc10,
  mingw-w64-crt-latest,
  mingw-w64-headers-latest,
}:
let
  pname = "gcc";
  version = "16.2.0";
  # The releases GCC 16.2.0 names for a build in its tree, which makes them
  # static, so cc1 imports no DLL of theirs.
  gmpVersion = "6.3.0";
  mpfrVersion = "4.2.2";
  mpcVersion = "1.3.1";

  src = fetchurl {
    url = "mirror://gnu/gcc/gcc-${version}/gcc-${version}.tar.xz";
    hash = "sha256-5nOOKVl/czJwcxqpBgDzf/3ARQed/CfsfoGSzIEIXD4=";
  };
  gmpSrc = fetchurl {
    url = "mirror://gnu/gmp/gmp-${gmpVersion}.tar.xz";
    hash = "sha256-o8K4AgG4nmhhb0rTC8Zq7kknw85Q4zkpyoGdXENTiJg=";
  };
  mpfrSrc = fetchurl {
    url = "mirror://gnu/mpfr/mpfr-${mpfrVersion}.tar.xz";
    hash = "sha256-tnugOD736KhWNzTi6InvXsPDuJigHQD6CmhprYHGzgE=";
  };
  mpcSrc = fetchurl {
    url = "mirror://gnu/mpc/mpc-${mpcVersion}.tar.gz";
    hash = "sha256-q2QkkvXPiCt0qgy3MM1BCoHtzb7IlRg86TDnBsHHWbg=";
  };

  target = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  inherit
    src
    gmpSrc
    mpfrSrc
    mpcSrc
    ;

  buildInputs = [
    gcc10
    binutils
  ];

  preConfigure = ''
    tar xf "$gmpSrc"
    mv gmp-${gmpVersion} gmp
    tar xf "$mpfrSrc"
    mv mpfr-${mpfrVersion} mpfr
    tar xf "$mpcSrc"
    mv mpc-${mpcVersion} mpc
    unset C_INCLUDE_PATH
    mkdir ../build
    cd ../build
    configureScript=../gcc-${version}/configure
  '';

  # GCC 16 embeds a manifest in its programs that sets their code page to
  # UTF-8, which windres compiles.  configure looks windres up under its bare
  # name, which PATH does not have, and the build stops without it.  windres
  # starts the preprocessor through cmd.exe, a program from outside the store,
  # unless --use-temp-file has it start the preprocessor itself.  The stdenv
  # splits configureFlags at spaces, so this is in the environment, where
  # configure takes a tool that is already set.
  WINDRES = "${target}-windres --use-temp-file";

  configureFlags = [
    "--target=${target}"
    "--with-headers=${mingw-w64-headers-latest}/include"
    "--with-libs=${mingw-w64-crt-latest}/lib"
    "--with-as=${binutils}/bin/${target}-as.exe"
    "--with-ld=${binutils}/bin/${target}-ld.exe"
    "--with-gnu-as"
    "--with-gnu-ld"
    "--enable-languages=c,c++"
    "--enable-fast-install"
    # Has ld write a hash of each program into its debug directory.
    "--enable-linker-build-id"
    "--enable-libstdcxx-visibility"
    "--with-default-libstdcxx-abi=new"
    "--disable-serial-configure"
    "--disable-analyzer"
    "--disable-bootstrap"
    "--disable-dependency-tracking"
    "--disable-decimal-float"
    "--disable-gcov"
    "--disable-install-libiberty"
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
    # GCC 16 comes without a libintl of its own, and the ladder has no
    # gettext.
    "--disable-nls"
    "--disable-plugin"
    "--disable-shared"
    "--disable-vtable-verify"
    "--disable-win32-registry"
    "--without-isl"
    "CC=${target}-gcc"
    "CXX=${target}-g++"
    "AR=${target}-ar"
    "LD=${target}-ld"
    "CFLAGS=-O1"
    "CXXFLAGS=-O1"
    "CFLAGS_FOR_TARGET=-O2"
    "CXXFLAGS_FOR_TARGET=-O0"
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  enableParallelBuilding = true;
  # gcc -v prints the top level's configure arguments, which would have the
  # compiler name the store paths of the headers and the runtime it holds
  # copies of.
  buildPhase = ''
    sed -e '/TOPLEVEL_CONFIGURE_ARGUMENTS=/d' -i Makefile
    make ''${enableParallelBuilding:+-j$NIX_BUILD_CORES}
  '';
  # strip removes libgcc's debugging information, for gcc10's reason, and the
  # programs keep their symbols, for gcc46-cxx's.
  #
  # What goes after that is what nothing downstream reads: the install-tools
  # directories, which run fixincludes again, libstdc++'s Python
  # pretty-printers with the script that has gdb load them, and the manual and
  # info pages.  rmdir fails the build if the directories hold anything else.
  installPhase = ''
    make ''${enableParallelInstalling:+-j$NIX_BUILD_CORES} 'STRIP=${target}-strip -p' install-strip
    libgccDir=$out/lib/gcc/${target}/${version}
    ${target}-strip -p --strip-debug "$libgccDir"/*.a "$libgccDir"/*.o
    rm -r "$out/libexec/gcc/${target}/${version}/install-tools" "$libgccDir/install-tools"
    rm -rf "$out/share/gcc-${version}/python" "$out/share/man" "$out/share/info"
    rm "$out/${target}/lib/libstdc++.a-gdb.py"
    rmdir "$out/share/gcc-${version}" "$out/share"
  '';
}
// {
  srcs = [
    src
    gmpSrc
    mpfrSrc
    mpcSrc
  ];
}
