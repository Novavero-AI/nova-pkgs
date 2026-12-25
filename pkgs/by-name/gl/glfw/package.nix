# GLFW, a library for windows, OpenGL contexts and input, built with CMake as
# glfw3.dll, whose import library is libglfw3dll.a.  It has no tests to run
# without a person to look at them, so the test programs are not built.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "3.5.1";
in
stdenv.mkDerivation {
  pname = "glfw";
  inherit version;

  src = fetchurl {
    url = "https://github.com/glfw/glfw/archive/refs/tags/${version}.tar.gz";
    name = "glfw-${version}.tar.gz";
    sha256 = "5234f4f29473e9a06bc7847d8371858dd135d38466eeeaa652fdc9f8f9ff0c20";
  };

  nativeBuildInputs = [ cmake ];

  cmakeFlags = [
    "-DBUILD_SHARED_LIBS=ON"
    "-DGLFW_BUILD_DOCS=OFF"
    "-DGLFW_BUILD_EXAMPLES=OFF"
    "-DGLFW_BUILD_TESTS=OFF"
  ];

  meta = {
    homepage = "https://www.glfw.org/";
    description = "Multi-platform library for creating OpenGL contexts and managing input, including keyboard, mouse, joystick and time";
    group = "Games and graphics";
  };
}
