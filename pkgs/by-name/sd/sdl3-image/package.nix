# SDL3_image, which reads and writes images for SDL3, built with CMake as
# SDL3_image.dll.
#
# It reads PNG with libpng, and JPEG, SVG, GIF, BMP, QOI, TGA and the other older
# formats with code of its own.  AVIF, TIFF and WebP need libavif, libtiff and
# libwebp, none of which is in the set.
#
# sdl3 is a propagated input, since SDL_image.h includes SDL's headers and
# sdl3-image.pc requires sdl3.  It requires libpng too, for itself alone
# (Requires.private), and pkg-config looks for what a file requires even so.
{
  stdenv,
  fetchurl,
  cmake,
  libpng,
  sdl3,
}:
let
  version = "3.4.10";
in
stdenv.mkDerivation {
  pname = "sdl3-image";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libsdl-org/SDL_image/releases/download/release-${version}/SDL3_image-${version}.tar.gz";
    sha256 = "081f583c499b34e0b573d84b7e13cdb6f74328eb35510e1a38504f22a20f7ebb";
  };

  nativeBuildInputs = [ cmake ];
  propagatedBuildInputs = [
    libpng
    sdl3
  ];

  # With SDLIMAGE_STRICT, a library that is neither turned off here nor found
  # fails the build.  With SDLIMAGE_DEPS_SHARED off, libpng's DLL is imported by
  # its store path, and not loaded by its name when an image is read.
  cmakeFlags = [
    "-DSDLIMAGE_STRICT=ON"
    "-DSDLIMAGE_DEPS_SHARED=OFF"
    "-DSDLIMAGE_SAMPLES=OFF"
    "-DSDLIMAGE_AVIF=OFF"
    "-DSDLIMAGE_TIF=OFF"
    "-DSDLIMAGE_WEBP=OFF"
  ];

  # The license of the QOI code it holds from elsewhere, beside its own.
  postInstall = ''
    sed -n '/^-- LICENSE/,/^SOFTWARE\.$/p' ../src/qoi.h > "$out/share/licenses/SDL3_image/LICENSE.qoi"
  '';

  meta = {
    homepage = "https://github.com/libsdl-org/SDL_image";
    description = "SDL image library";
    group = "Games and graphics";
  };
}
