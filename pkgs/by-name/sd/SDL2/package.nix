# SDL2, the Simple DirectMedia Layer, built with CMake as SDL2.dll, which
# reaches the screen, the sound and the controllers through Windows' own
# DLLs.
#
# sdl2.pc is what a MinGW program needs to have a WinMain: it defines main as
# SDL_main and links SDL2main, whose WinMain calls it, and -mwindows, which
# gives the program no console.
#
# The archive's Android projects are left in it.  They hold two symbolic
# links, which busybox's tar cannot make, and a prebuilt gradle-wrapper.jar,
# and no build for Windows reads them.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "2.32.10";
in
stdenv.mkDerivation {
  pname = "SDL2";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libsdl-org/SDL/releases/download/release-${version}/SDL2-${version}.tar.gz";
    sha256 = "5f5993c530f084535c65a6879e9b26ad441169b3e25d789d83287040a9ca5165";
  };

  unpackPhase = ''
    runHook preUnpack
    tar xf "$src" --exclude="SDL2-$version/android-project*"
    cd "SDL2-$version"
    runHook postUnpack
  '';

  nativeBuildInputs = [ cmake ];

  # sdl2.pc and sdl2-config put the prefix before each of these, which cmake's
  # setup hook gives as absolute paths.
  cmakeFlags = [
    "-DCMAKE_INSTALL_BINDIR=bin"
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DCMAKE_INSTALL_LIBDIR=lib"
  ];

  # The license texts of the code SDL2 holds from elsewhere, beside its own.
  # The C files begin with theirs.
  postInstall = ''
    licenses=$out/share/licenses/SDL2
    mkdir -p "$licenses"
    cp ../src/video/yuv2rgb/LICENSE "$licenses/LICENSE.yuv2rgb"
    sed '/^#/,$d' ../src/libm/e_atan2.c > "$licenses/LICENSE.libm"
    sed '/^#/,$d' ../src/test/SDL_test_md5.c > "$licenses/LICENSE.md5"
  '';

  meta = {
    homepage = "https://www.libsdl.org/";
    description = "Cross-platform development library";
    group = "Games and graphics";
  };
}
