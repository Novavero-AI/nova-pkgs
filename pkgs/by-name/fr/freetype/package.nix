# FreeType, the font rendering library, built with CMake as libfreetype.dll,
# which imports the DLLs of zlib, bzip2, libpng and brotli for compressed
# fonts and for the images in colour fonts.
#
# freetype2.pc requires those four, for itself alone (Requires.private), and
# pkg-config looks for what a file requires even so, so a package that takes
# FreeType takes them with it.
{
  stdenv,
  fetchurl,
  brotli,
  bzip2,
  cmake,
  libpng,
  pkg-config,
  zlib,
}:
let
  version = "2.15.0";
in
stdenv.mkDerivation {
  pname = "freetype";
  inherit version;

  src = fetchurl {
    url = "https://download.savannah.gnu.org/releases/freetype/freetype-${version}.tar.xz";
    sha256 = "93cd47eb719c325107f2d3cf087d06299e944c3b48a40b55537302304dea1dd5";
  };

  nativeBuildInputs = [
    cmake
    pkg-config
  ];
  propagatedBuildInputs = [
    brotli
    bzip2
    libpng
    zlib
  ];

  # The filters for LCD screens, which FT_Library_SetLcdFilter chooses from, are
  # off in the release and on in nixpkgs' FreeType, so a program draws the same
  # text with either.
  postPatch = ''
    substituteInPlace include/freetype/config/ftoption.h \
      --replace-fail '/* #define FT_CONFIG_OPTION_SUBPIXEL_RENDERING */' \
        '#define FT_CONFIG_OPTION_SUBPIXEL_RENDERING'
  '';

  # CMake leaves out a library it does not find, unless that library is
  # required.
  #
  # With HarfBuzz on, FreeType loads libharfbuzz-0.dll by that name when it
  # runs, which is whichever one Windows finds on the PC.
  #
  # freetype2.pc puts the prefix before the last two, which cmake's setup hook
  # gives as absolute paths.
  cmakeFlags = [
    "-DBUILD_SHARED_LIBS=ON"
    "-DFT_DISABLE_HARFBUZZ=ON"
    "-DFT_REQUIRE_BROTLI=ON"
    "-DFT_REQUIRE_BZIP2=ON"
    "-DFT_REQUIRE_PNG=ON"
    "-DFT_REQUIRE_ZLIB=ON"
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DCMAKE_INSTALL_LIBDIR=lib"
  ];

  # The project's CMake files have no tests.  varc and outline-reverse are the
  # two of its Meson tests that need no font from elsewhere, and lcd.c draws a
  # glyph through an LCD filter.
  doCheck = true;
  checkPhase = ''
    runHook preCheck

    cat > lcd.c << 'EOF'
    #include <ft2build.h>
    #include FT_FREETYPE_H
    #include FT_LCD_FILTER_H
    int main (int argc, char **argv)
    {
      FT_Library library;
      FT_Face face;
      return argc != 2
             || FT_Init_FreeType (&library)
             || FT_Library_SetLcdFilter (library, FT_LCD_FILTER_DEFAULT)
             || FT_New_Face (library, argv[1], 0, &face)
             || FT_Set_Pixel_Sizes (face, 0, 32)
             || FT_Load_Glyph (face, 1, FT_LOAD_DEFAULT)
             || FT_Render_Glyph (face->glyph, FT_RENDER_MODE_LCD)
             || face->glyph->bitmap.pixel_mode != FT_PIXEL_MODE_LCD
             || face->glyph->bitmap.width == 0;
    }
    EOF
    compile() { gcc -Iinclude -I../include "$1" libfreetype.dll.a -o "$2"; }
    compile lcd.c lcd.exe
    compile ../tests/varc/main.c varc.exe
    compile ../tests/outline-reverse/main.c outline-reverse.exe
    ./lcd.exe ../tests/data/varc-static-gvar.ttf
    ./varc.exe
    ./outline-reverse.exe

    runHook postCheck
  '';

  # LICENSE.TXT leaves the choice between FTL.TXT and GPLv2.TXT, and names the
  # licenses that the BDF and PCF drivers have in their READMEs.
  #
  # The headers of dlg, the library that writes a debug build's log, are for
  # that build alone, and the archive lacks their license.
  postInstall = ''
    rm -r "$out/include/freetype2/dlg"
    licenses=$out/share/licenses/freetype
    mkdir -p "$licenses"
    cp ../docs/FTL.TXT ../docs/GPLv2.TXT "$licenses"
    cp ../src/bdf/README "$licenses/README.bdf"
    cp ../src/pcf/README "$licenses/README.pcf"
  '';

  meta = {
    homepage = "https://freetype.org/";
    description = "Font rendering engine";
    group = "Libraries";
  };
}
