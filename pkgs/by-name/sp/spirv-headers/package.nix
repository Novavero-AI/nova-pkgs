# The Khronos Group's SPIR-V headers, with the grammar in JSON that SPIRV-Tools is
# made from, and the CMake package that names them.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.4.370.0";
in
stdenv.mkDerivation {
  pname = "spirv-headers";
  inherit version;

  src = fetchurl {
    url = "https://github.com/KhronosGroup/SPIRV-Headers/archive/refs/tags/vulkan-sdk-${version}.tar.gz";
    name = "SPIRV-Headers-${version}.tar.gz";
    sha256 = "81774784df75dbb93a5eb0561e66e90f656bf412f5ddd232cce7360e13fe0263";
  };

  nativeBuildInputs = [ cmake ];

  meta = {
    homepage = "https://github.com/KhronosGroup/SPIRV-Headers";
    description = "Machine-readable components of the Khronos SPIR-V Registry";
    group = "Games and graphics";
  };
}
