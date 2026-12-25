# The Khronos Vulkan loader, built with CMake as vulkan-1.dll and its import
# library.  The loader finds the machine's drivers and layers through the
# registry and the display adapters Windows lists, wherever its own file is.
#
# A GPU driver's installer puts a vulkan-1.dll in System32.  A program built
# with this package imports this DLL by its store path (the stdenv's fixup),
# so it loads this one.  A program that does not import the loader, and loads
# vulkan-1.dll by name with LoadLibrary, gets System32's unless it names this
# package's DLL in runtimeDlls.
#
# vulkan-headers is a propagated input, since what includes vulkan/vulkan.h
# and links the loader needs both, and vulkan.pc names the headers' include
# directory, as nixpkgs' recipe has it.
{
  stdenv,
  fetchurl,
  cmake,
  pkg-config,
  vulkan-headers,
}:
let
  version = "1.4.370.0";
in
stdenv.mkDerivation {
  pname = "vulkan-loader";
  inherit version;

  src = fetchurl {
    url = "https://github.com/KhronosGroup/Vulkan-Loader/archive/refs/tags/vulkan-sdk-${version}.tar.gz";
    name = "Vulkan-Loader-${version}.tar.gz";
    sha256 = "9cee8f35624609197e5d9893867bd49b6be2c527099925bf782c916883abaff3";
  };

  # The project writes vulkan.pc only where it finds pkg-config.
  nativeBuildInputs = [
    cmake
    pkg-config
  ];
  propagatedBuildInputs = [ vulkan-headers ];

  # The assembly that forwards the functions the loader does not know is
  # written for MASM, which is not in the set, and for GNU as.
  cmakeFlags = [
    "-DUSE_GAS=ON"
    "-DCMAKE_INSTALL_INCLUDEDIR=${vulkan-headers}/include"
  ];

  # The license text of the cJSON the loader holds, beside its own.
  postInstall = ''
    mkdir -p "$out/share/licenses/vulkan-loader"
    sed '/^#/,$d' ../loader/cJSON.c > "$out/share/licenses/vulkan-loader/LICENSE.cJSON.c"
  '';

  meta = {
    homepage = "https://github.com/KhronosGroup/Vulkan-Loader";
    description = "Vulkan ICD loader";
    group = "Games and graphics";
  };
}
