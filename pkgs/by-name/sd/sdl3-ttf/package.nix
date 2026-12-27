# SDL3_ttf, which draws text from font files with SDL3, built with CMake as
# SDL3_ttf.dll.  FreeType reads the fonts.
#
# Scripts whose letters join or change places, such as Arabic and Devanagari,
# need HarfBuzz, and emoji that are SVG images need PlutoSVG.  Neither is in the
# set.
#
# sdl3 is a propagated input, since SDL_ttf.h includes SDL's headers and
# sdl3-ttf.pc requires sdl3.  It requires freetype2 too, for itself alone
# (Requires.private), and pkg-config looks for what a file requires even so.
{
  stdenv,
  fetchurl,
  cmake,
  freetype,
  sdl3,
}:
let
  version = "3.2.2";
in
stdenv.mkDerivation {
  pname = "sdl3-ttf";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libsdl-org/SDL_ttf/releases/download/release-${version}/SDL3_ttf-${version}.tar.gz";
    sha256 = "63547d58d0185c833213885b635a2c0548201cc8f301e6587c0be1a67e1e045d";
  };

  nativeBuildInputs = [ cmake ];
  propagatedBuildInputs = [
    freetype
    sdl3
  ];

  cmakeFlags = [
    "-DSDLTTF_STRICT=ON"
    "-DSDLTTF_SAMPLES=OFF"
    "-DSDLTTF_HARFBUZZ=OFF"
    "-DSDLTTF_PLUTOSVG=OFF"
  ];

  meta = {
    homepage = "https://github.com/libsdl-org/SDL_ttf";
    description = "SDL TrueType font library";
    group = "Games and graphics";
  };
}
