# XZ Utils, the xz compressor and its library liblzma: liblzma.dll, the static
# library, and xz.exe, xzdec.exe, lzmadec.exe and lzmainfo.exe, which import the
# DLL.
#
# It is built with CMake and not with its configure script, which is made for
# the archive and is not in the project's repository, so that all that the
# build reads can be compared with the repository.
#
# For Windows the CMake project has no links to xz, such as unxz and xzcat, no
# scripts, such as xzgrep, and no man pages.  The programs speak English alone:
# their translations need gettext, which is not in the set.
#
# The check phase runs the project's tests.  Those that are scripts CMake leaves
# out on Windows, where it cannot start one, so bash runs them after the others.
# Not run are test_scripts.sh, which tests the scripts that are not installed,
# and test_linux_cgroup.sh.
#
#   nova-nix build . -A xz
#   .\result\bin\xz.exe --version
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "5.8.5";
in
stdenv.mkDerivation {
  pname = "xz";
  inherit version;

  src = fetchurl {
    url = "https://github.com/tukaani-project/xz/releases/download/v${version}/xz-${version}.tar.xz";
    sha256 = "753b33d20371fc0765e202763ef7771000b255fcb0b73951cf8c2baa86be47d2";
  };

  nativeBuildInputs = [ cmake ];

  cmakeFlags = [ "-DBUILD_SHARED_LIBS=ON" ];

  # The CMake project builds the DLL or the static library, so a second build
  # directory has the static one.  A project that links statically looks for
  # liblzma.a alone.
  postBuild = ''
    (
      cd ..
      cmakeBuildDir=static
      cmakeFlags=-DBUILD_SHARED_LIBS=OFF
      cmakeConfigurePhase
      make -j"$NIX_BUILD_CORES" liblzma
    )
  '';

  # The scripts look for the programs by names without .exe.  Where there is no
  # xz they end with a status that ends the build, and an xzdec that they do not
  # find they leave untested.
  doCheck = true;
  checkTarget = "test";
  postCheck = ''
    export srcdir="$PWD/../tests"
    cp xz.exe xz
    cp xzdec.exe xzdec
    flags="-DHAVE_STDBOOL_H -DHAVE_INTTYPES_H -I../src/common -I../src/liblzma/api"
    gcc $flags "$srcdir/create_compress_files.c" -o create_compress_files.exe
    gcc $flags "$srcdir/decode_byte_by_byte.c" -o decode_byte_by_byte.exe -L. -llzma
    bash "$srcdir/test_files.sh" .
    bash "$srcdir/test_suffix.sh" .
    for file in abc text random; do
      bash "$srcdir/test_compress.sh" "compress_generated_$file" .
    done
  '';

  postInstall = ''
    cp ../static/liblzma.a "$prefix/lib"
  '';

  meta = {
    homepage = "https://tukaani.org/xz/";
    description = "General-purpose data compression software, successor of LZMA";
    group = "Libraries";
    mainProgram = "xz";
  };
}
