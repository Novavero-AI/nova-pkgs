# GNU binutils that run on x86_64 Windows and write x86_64-w64-mingw32: the
# assembler and linker of gcc-native-x86_64, and the tools the bootstrap
# stdenv and the package set's stdenv run.  gcc-x86_64 and binutils-x86_64
# build them in the seed stdenv.
#
# This is a Canadian cross: the stdenv's i686-pc-mingw32 is the build, and
# x86_64-w64-mingw32 is both the host and the target.  With those two the
# same, the programs install under their own names, as bin/<name>.exe.
#
# The source and the flags are binutils-x86_64's, whose recipe gives the
# reasons.  gcc-x86_64's libgcc is static, so the programs import no DLL of
# GCC's.
{
  seedStdenv,
  binutils-x86_64,
  gcc-latest,
  gcc-x86_64,
}:
let
  pname = "binutils";
  inherit (builtins.parseDrvName binutils-x86_64.name) version;
  target = "x86_64-w64-mingw32";
  # The target of gcc-latest, the build machine's compiler.
  build = "i686-w64-mingw32";
in
seedStdenv.mkDerivation {
  name = "${pname}-${version}";
  inherit pname;

  inherit (binutils-x86_64) src preConfigure makeFlags;

  # dllpath.patch gives ld --enable-dllpath-section, which pads each DLL name a
  # program imports to a slot with room for a path.  dllpath
  # (pkgs/by-name/dl/dllpath) then writes the DLL's store path into the slot,
  # as an ELF RUNPATH names where a library is.  The package set's stdenv links
  # with the flag (pkgs/stdenv/windows/wrap-cc.sh).  Without it ld writes the
  # bytes it writes unpatched.
  #
  # implib-timestamp.patch has ld's --no-insert-timestamp, which every link of
  # the stdenvs gets, keep the time of the link out of the import library of a
  # DLL as well as out of the DLL.
  patches = [
    ./dllpath.patch
    ./implib-timestamp.patch
  ];

  buildInputs = [
    gcc-latest
    gcc-x86_64
    binutils-x86_64
  ];

  configureFlags = [
    "--host=${target}"
    "--target=${target}"
    "--enable-64-bit-bfd"
    "--enable-deterministic-archives"
    "--disable-werror"
    "--disable-nls"
    "--disable-dependency-tracking"
    "--with-lib-path=:"
    "CC=${target}-gcc"
    "AR=${target}-ar"
    "LD=${target}-ld"
    # The build is not the host, so configure takes the build machine's
    # compiler to be named gcc unless this names one, and PATH has no gcc.
    "CC_FOR_BUILD=${build}-gcc"
    "CFLAGS=-O2"
    "LDFLAGS=-Wl,--no-insert-timestamp"
  ];

  enableParallelBuilding = true;
}
