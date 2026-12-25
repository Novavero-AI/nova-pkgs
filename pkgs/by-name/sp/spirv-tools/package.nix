# SPIRV-Tools, the programs and libraries that check, optimise, assemble and
# disassemble SPIR-V, built with CMake as nixpkgs builds it: static libraries,
# which the programs link, and libSPIRV-Tools-shared.dll, which assembles,
# disassembles and validates, and has no optimiser.
#
# Its tests need GoogleTest, Effcee, RE2 and Abseil, which are not in the set, and
# are not built.  The check after the install runs the programs.
{
  stdenv,
  fetchurl,
  cmake,
  python3,
  spirv-headers,
}:
let
  version = "1.4.370.0";
in
stdenv.mkDerivation {
  pname = "spirv-tools";
  inherit version;

  src = fetchurl {
    url = "https://github.com/KhronosGroup/SPIRV-Tools/archive/refs/tags/vulkan-sdk-${version}.tar.gz";
    name = "SPIRV-Tools-${version}.tar.gz";
    sha256 = "0be17a836252c1337b9a9a77a77d3d9fcc7bf6f6c9b13b8c5106639b96a838a7";
  };

  nativeBuildInputs = [
    cmake
    python3
  ];

  # What the programs print beside their version, in place of git's answer or the
  # time.
  FORCED_BUILD_VERSION_DESCRIPTION = "vulkan-sdk-${version}";

  # CMake turns the backslashes of a PATH into slashes.  The .pc files put the
  # prefix before the two directories, which cmake's setup hook gives as absolute
  # paths.
  cmakeFlags = [
    "-DSPIRV-Headers_SOURCE_DIR:PATH=${spirv-headers}"
    "-DSPIRV_SKIP_TESTS=ON"
    "-DSPIRV_WERROR=OFF"
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DCMAKE_INSTALL_LIBDIR=lib"
  ];

  # ld writes the time into the import library, which objcopy -D takes out.  The
  # tables in the libraries are made from the headers' grammar.
  postInstall = ''
    objcopy -D "$prefix/lib/libSPIRV-Tools-shared.dll.a"
    mkdir -p "$out/share/licenses/spirv-tools"
    cp "${spirv-headers}/share/licenses/spirv-headers/LICENSE" \
      "$out/share/licenses/spirv-tools/LICENSE.spirv-headers"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$prefix/bin/spirv-val" --version | grep '^SPIRV-Tools v[0-9.]* vulkan-sdk-${version}'
    printf '%s\n' 'OpCapability Shader' 'OpCapability Linkage' \
      'OpMemoryModel Logical GLSL450' > module.spvasm
    "$prefix/bin/spirv-as" module.spvasm -o module.spv
    "$prefix/bin/spirv-val" module.spv
    "$prefix/bin/spirv-opt" -O module.spv -o optimised.spv
    "$prefix/bin/spirv-dis" optimised.spv | grep 'OpMemoryModel Logical GLSL450'
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://github.com/KhronosGroup/SPIRV-Tools";
    description = "Tools and libraries for processing SPIR-V modules";
    group = "Build tools";
  };
}
