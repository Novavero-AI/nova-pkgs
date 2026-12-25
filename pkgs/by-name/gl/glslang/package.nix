# glslang, the Khronos Group's compiler of GLSL and HLSL to SPIR-V, built with
# CMake on the set's SPIRV-Tools: glslang.exe, the same program by its older name
# glslangValidator.exe, and static libraries.
#
# The libraries are static, where nixpkgs has shared ones: their interface is C++,
# and each DLL would have a C++ runtime of its own.  A program that links
# Vulkan::glslang, FindVulkan's target, has to name SPIRV-Tools-opt after it, which
# glslang::glslang, the target of glslang's own CMake package, names itself.
#
# Its tests need GoogleTest, which is not in the set, and are not built.  The check
# after the install compiles a shader.
{
  stdenv,
  fetchurl,
  cmake,
  python3,
  spirv-tools,
}:
let
  version = "16.7.0";
in
stdenv.mkDerivation {
  pname = "glslang";
  inherit version;

  src = fetchurl {
    url = "https://github.com/KhronosGroup/glslang/archive/refs/tags/${version}.tar.gz";
    name = "glslang-${version}.tar.gz";
    sha256 = "68b6beb0d4575fdac61b0530a46a427993543124f751fd08954048b4bf6ec04e";
  };

  nativeBuildInputs = [
    cmake
    python3
  ];
  propagatedBuildInputs = [ spirv-tools ];

  # glslang copies glslangValidator.exe to this directory below the prefix, which
  # cmake's setup hook gives as an absolute path.
  cmakeFlags = [
    "-DCMAKE_INSTALL_BINDIR=bin"
    "-DBUILD_EXTERNAL=OFF"
    "-DALLOW_EXTERNAL_SPIRV_TOOLS=ON"
    "-DGLSLANG_TESTS=OFF"
  ];

  # The programs hold SPIRV-Tools too.
  postInstall = ''
    mkdir -p "$out/share/licenses/glslang"
    cp -r "${spirv-tools}/share/licenses/spirv-tools" "$out/share/licenses/glslang"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$prefix/bin/glslang" --version
    printf '%s\n' '#version 450' 'void main() {}' > shader.vert
    "$prefix/bin/glslangValidator" -V -Os shader.vert -o shader.spv
    "${spirv-tools}/bin/spirv-val" shader.spv
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://github.com/KhronosGroup/glslang";
    description = "Khronos reference front-end for GLSL and ESSL";
    group = "Build tools";
    mainProgram = "glslang";
  };
}
