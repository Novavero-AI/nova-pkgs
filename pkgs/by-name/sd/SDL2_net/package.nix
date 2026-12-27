# SDL2_net, a small library for TCP and UDP beside SDL2, built with CMake as
# SDL2_net.dll.
#
# SDL2 is a propagated input, since SDL_net.h includes SDL's headers and
# SDL2_net.pc requires sdl2, as nixpkgs' recipe has it.
{
  stdenv,
  fetchurl,
  cmake,
  SDL2,
}:
let
  version = "2.4.0";
in
stdenv.mkDerivation {
  pname = "SDL2_net";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libsdl-org/SDL_net/releases/download/release-${version}/SDL2_net-${version}.tar.gz";
    sha256 = "9cbca2527feb3f1a622d48ba65cc7dee9b1e3f2c55ceafb7d7720bb058aafb30";
  };

  nativeBuildInputs = [ cmake ];
  propagatedBuildInputs = [ SDL2 ];

  # SDL2_net.pc puts the prefix before each of the directories, which cmake's
  # setup hook gives as absolute paths.
  cmakeFlags = [
    "-DCMAKE_INSTALL_BINDIR=bin"
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DCMAKE_INSTALL_LIBDIR=lib"
    "-DSDL2NET_SAMPLES=OFF"
  ];

  meta = {
    homepage = "https://github.com/libsdl-org/SDL_net";
    description = "SDL multiplatform networking library";
    group = "Games and graphics";
  };
}
