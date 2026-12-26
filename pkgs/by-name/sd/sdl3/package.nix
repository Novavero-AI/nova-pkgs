# SDL3, the Simple DirectMedia Layer, built with CMake as SDL3.dll, which
# reaches the screen, the sound and the controllers through Windows' own
# DLLs.  It loads Direct3D, OpenGL and Vulkan by name, which Windows and the
# graphics driver put in System32, so it needs no library of the set.
#
# Its GameInput driver is left out, since MinGW-w64 has no gameinput.h.  SDL
# uses that one only where a program asks for it, and controllers come
# through its others.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "3.4.22";
in
stdenv.mkDerivation {
  pname = "sdl3";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libsdl-org/SDL/releases/download/release-${version}/SDL3-${version}.tar.gz";
    sha256 = "60311d7eb782ba4db8dcf29c01c25e04071973a464a31dd96016dcdbe3ec9427";
  };

  nativeBuildInputs = [ cmake ];

  cmakeFlags = [ "-DSDL_TESTS=OFF" ];

  # The license texts of the code SDL3 holds from elsewhere, beside its own.
  # MD5's is the head of its C file.  SDL installs its own to this directory.
  postInstall = ''
    licenses=$out/share/licenses/SDL3
    cp ../src/video/yuv2rgb/LICENSE "$licenses/LICENSE.yuv2rgb"
    sed '/^#/,$d' ../src/test/SDL_test_md5.c > "$licenses/LICENSE.md5"
  '';

  meta = {
    homepage = "https://www.libsdl.org/";
    description = "Cross-platform development library";
    group = "Games and graphics";
  };
}
