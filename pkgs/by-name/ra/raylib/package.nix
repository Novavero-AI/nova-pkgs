# raylib, a library for games, built with CMake as libraylib.dll, on the set's
# GLFW in place of the copy in its source.
#
# INCLUDE_EVERYTHING adds the image, font and sound formats raylib leaves out
# by default, as nixpkgs' recipe does.  The two options turned off after it are
# no formats: with the first a program has to swap the frame and poll the input
# itself, and with the second one waits for the next frame in a busy loop.
#
# raylib.pc requires glfw3, for itself alone (Requires.private), and pkg-config
# looks for what a file requires even so, so a package that takes raylib takes
# glfw with it.
{
  stdenv,
  fetchurl,
  cmake,
  glfw,
}:
let
  version = "6.2";
in
stdenv.mkDerivation {
  pname = "raylib";
  inherit version;

  src = fetchurl {
    url = "https://github.com/raysan5/raylib/archive/refs/tags/${version}.tar.gz";
    name = "raylib-${version}.tar.gz";
    sha256 = "df7a13129b1bec9e73a6962efff170beba310ee6eab8f94cd000b7316b4db5ee";
  };

  nativeBuildInputs = [ cmake ];
  propagatedBuildInputs = [ glfw ];

  cmakeFlags = [
    "-DBUILD_SHARED_LIBS=ON"
    "-DBUILD_EXAMPLES=OFF"
    "-DUSE_EXTERNAL_GLFW=ON"
    "-DCUSTOMIZE_BUILD=ON"
    "-DINCLUDE_EVERYTHING=ON"
    "-DSUPPORT_CUSTOM_FRAME_CONTROL=OFF"
    "-DSUPPORT_BUSY_WAIT_LOOP=OFF"
  ];

  # The DLL holds these files of others, whose licenses ask that their notices
  # go with it.
  postInstall = ''
    mkdir -p "$out/share/licenses/raylib"
    for file in cgltf.h m3d.h par_shapes.h qoa.h qoaplay.c qoi.h tinyobj_loader_c.h vox_loader.h; do
      sed -En '/Copyright \([cC]\)/,/SOFTWARE\.$|SPDX/p' "../src/external/$file" \
        > "$out/share/licenses/raylib/LICENSE.$file"
      test -s "$out/share/licenses/raylib/LICENSE.$file"
    done
  '';

  meta = {
    homepage = "https://www.raylib.com/";
    description = "Simple and easy-to-use library to enjoy videogames programming";
    group = "Games and graphics";
  };
}
