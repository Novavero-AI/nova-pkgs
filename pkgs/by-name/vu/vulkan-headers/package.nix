# The Khronos Group's Vulkan headers, with the registry (vk.xml) they are
# generated from and the CMake package that names them.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.4.370.0";
in
stdenv.mkDerivation {
  pname = "vulkan-headers";
  inherit version;

  src = fetchurl {
    url = "https://github.com/KhronosGroup/Vulkan-Headers/archive/refs/tags/vulkan-sdk-${version}.tar.gz";
    name = "Vulkan-Headers-${version}.tar.gz";
    sha256 = "e5c30210ffe513138552c12f5e3cc98224c9982df6ed93a4b7c76e7a8524ac1e";
  };

  nativeBuildInputs = [ cmake ];

  meta = {
    homepage = "https://github.com/KhronosGroup/Vulkan-Headers";
    description = "Vulkan header files and API registry";
    group = "Games and graphics";
  };
}
