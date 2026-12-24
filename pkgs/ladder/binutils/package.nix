# GNU binutils for i686-w64-mingw32: the assembler, linker, archiver and
# object tools of the i686 GCC rungs, which run on i686 Windows and write i686
# PE and COFF.  tinycc-native compiles them in the seed stdenv.
#
# The target's vendor is w64, for which GCC takes MinGW-w64's features; for
# any other it takes those of the older mingw.org runtime.  The stdenv's
# triple, i686-pc-mingw32, stays the build and the host, so configure takes
# the tools for a cross toolchain's, and they install as
# bin/i686-w64-mingw32-<name>.exe, the names the GCC rungs look them up under.
#
# The programs import msvcrt.dll and kernel32.dll alone, and need the
# msvcrt.dll of Windows Vista or later.
{
  seedStdenv,
  fetchurl,
}:
let
  pname = "binutils";
  version = "2.41";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  src = fetchurl {
    url = "mirror://gnu/binutils/binutils-${version}.tar.xz";
    hash = "sha256-rppXieI0WeWWBuZxRyPy0//DHAMXQZHvDQFb3wYAdFA=";
  };

  patches = [
    # binutils defines __attribute__ away for a compiler that is not GCC, and
    # TinyCC's headers spell __stdcall as an attribute.  Without the patch, a
    # source that defines it away before it reads windows.h calls the Windows
    # API as cdecl and pops the arguments the function has already popped, and
    # a structure declared packed loses its layout.
    ./fix-tinycc-attribute.patch
    # msvcrt.dll has no mkstemp, and the open that ar, ranlib, objcopy and
    # strip use in its place for their temporary output is in text mode.  The
    # copy into place then ends at the first 0x1A byte, which cuts an archive
    # of libgcc's objects short.  MinGW-w64's runtime has a mkstemp, so the
    # binutils GCC compiles need no such patch.
    ./temp-file-binary.patch
  ];

  # alloca as a macro, and an rpcdce.h, which TinyCC's headers lack.
  buildInputs = [ ./compat ];

  configureFlags = [
    "--target=i686-w64-mingw32"
    # The bundled libintl declares alloca as returning char *, which tcc,
    # declaring it itself, rejects.
    "--disable-nls"
    # bfd reads its plugin directory with opendir, which msvcrt.dll lacks.
    "--disable-plugins"
    # libctf includes sys/param.h, which TinyCC's headers lack.  Without it ld
    # drops a .ctf section, which GCC writes only for -gctf.
    "--disable-libctf"
    # A cross toolchain does not install libsframe by default.  libtool
    # unpacks a library that is not installed into the one that links it,
    # member by member, and tcc -ar keeps the first 15 characters of a
    # member's name, which libsframe's three objects share.
    "--enable-install-libbfd"
    "--enable-deterministic-archives"
    # With tracking on, make's jobs race over a file in ld/.deps, and a single
    # build reads no dependency file.
    "--disable-dependency-tracking"
    # Leaves ld no built-in search path.  ld's build splits the path at each
    # colon, a drive letter's included.
    "--with-lib-path=:"
  ];

  # make runs makeinfo for bfd's manual.  The ladder has none, and the build
  # fails without one.  With true in its place, the manual the archive ships
  # is installed.
  makeFlags = [ "MAKEINFO=true" ];

  enableParallelBuilding = true;
}
