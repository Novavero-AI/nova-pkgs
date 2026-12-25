# shaderc, built with CMake on the set's glslang and SPIRV-Tools: glslc.exe, which
# compiles GLSL and HLSL to SPIR-V, and the static libshaderc_combined.a, for a C++
# program that compiles shaders as it runs.  Each holds all that it needs of the
# other two packages.
#
# CMake's FindVulkan finds glslc in a build that takes this package beside
# vulkan-loader.
#
# libshaderc_shared.dll, with the shaderc.pc that links it, is left out, because a
# program that has compiled a shader with it can crash as it exits.  The toolchain
# has the C++ runtime as a static library alone, so the DLL has one of its own,
# which writes out cout after mingw-w64's runtime has freed the DLL's thread-local
# storage, and reads that storage to do so.  The DLL can be installed once that
# runtime clears the key of the storage that it frees.
#
# libshaderc.a and its shaderc_static.pc are left out: they need libshaderc_util.a,
# which shaderc does not install.
#
# Its tests need GoogleTest, which is not in the set, and are not built.
{
  stdenv,
  fetchurl,
  cmake,
  python3,
  glslang,
  spirv-headers,
  spirv-tools,
}:
let
  version = "2026.5";

  # The first lines of what glslc --version says.
  versions = ''
    shaderc v${version}
    spirv-tools vulkan-sdk-${spirv-tools.version}
    glslang ${glslang.version}
  '';
in
stdenv.mkDerivation {
  pname = "shaderc";
  inherit version;

  src = fetchurl {
    url = "https://github.com/google/shaderc/archive/refs/tags/v${version}.tar.gz";
    name = "shaderc-${version}.tar.gz";
    sha256 = "3fc77a44b18ab866009575675fb0cfd0c2953677d78d78e99b787f898c8b0d4b";
  };

  # The .pc files take their version from CHANGES, whose newest entry names a
  # release candidate, which shaderc's pattern passes over for the release before.
  #
  # The script asks git for what glslc --version says, or takes the time.
  postPatch = ''
    substituteInPlace CHANGES --replace-fail 'v${version}-rc1 ' 'v${version} '
    cat > utils/update_build_version.py << 'EOF'
    import sys

    with open(sys.argv[-1], "w") as file:
        for line in """${versions}""".splitlines():
            file.write(f'"{line}\\n"\n')
    EOF
  '';

  nativeBuildInputs = [
    cmake
    python3
  ];
  buildInputs = [ glslang ];

  # CMake turns the backslashes of a PATH into slashes.  The .pc files put the
  # prefix before the two directories, which cmake's setup hook gives as absolute
  # paths.
  cmakeFlags = [
    "-DCMAKE_PROJECT_shaderc_INCLUDE:PATH=${./packages.cmake}"
    "-DSPIRV-Headers_SOURCE_DIR:PATH=${spirv-headers}"
    "-Dspirv-tools_SOURCE_DIR:PATH=${spirv-tools}"
    "-DSHADERC_SKIP_TESTS=ON"
    "-DSHADERC_SKIP_EXAMPLES=ON"
    "-DSHADERC_SKIP_COPYRIGHT_CHECK=ON"
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DCMAKE_INSTALL_LIBDIR=lib"
  ];

  # An archive has no link to complete it, so libshaderc_combined.a gets the object
  # files of the other two packages here.  CMake has put libSPIRV-Tools-opt.a into it
  # whole, where no linker reads it.
  postBuild = ''
    {
      echo create libshaderc/combined.a
      echo addlib libshaderc/libshaderc_combined.a
      echo delete libSPIRV-Tools-opt.a
      printf 'addlib %s\n' \
        "${glslang}/lib/libglslang.a" "${spirv-tools}"/lib/libSPIRV-Tools{-opt,}.a
      echo save
      echo end
    } | "$AR" -M
    mv libshaderc/combined.a libshaderc/libshaderc_combined.a
  '';

  # glslc and the library hold glslang and SPIRV-Tools, whose licenses glslang's
  # folder has.
  postInstall = ''
    rm "$prefix"/{bin/libshaderc_shared.dll,lib/libshaderc_shared.dll.a,lib/libshaderc.a} \
      "$prefix"/lib/pkgconfig/shaderc{,_static}.pc
    mkdir -p "$out/share/licenses/shaderc"
    cp -r "${glslang}/share/licenses/glslang" "$out/share/licenses/shaderc"
  '';

  # Optimising puts the function into main, and an error names its file and line.
  # compile.c does the same with the library, which holds object files alone.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    PATH="$prefix/bin:${spirv-tools}/bin:$PATH"
    glslc --version
    [[ $(glslc --version | tr -d '\r') == "${versions}"* ]]
    printf '%s\n' '#version 450' 'layout(location = 0) in float x;' \
      'layout(location = 0) out float y;' 'float twice(float a) { return a + a; }' \
      'void main() { y = twice(x); }' > good.frag
    printf '%s\n' 'float4 main(float4 at : POSITION) : SV_POSITION { return at; }' > good.hlsl
    printf '%s\n' '#version 450' 'void main() { y = 1.0; }' > wrong.frag

    glslc good.frag -o plain.spv
    glslc -O good.frag -o optimised.spv
    glslc -O -fshader-stage=vertex good.hlsl -o hlsl.spv
    for module in plain optimised hlsl; do
      spirv-val "$module.spv"
      spirv-dis "$module.spv" -o "$module.spvasm"
    done
    grep OpFunctionCall plain.spvasm
    if grep OpFunctionCall optimised.spvasm; then exit 1; fi
    if glslc wrong.frag -o wrong.spv 2> glslc.said; then exit 1; fi
    grep "^wrong.frag:2: error: 'y'" glslc.said

    if "$AR" t "$prefix/lib/libshaderc_combined.a" | tr -d '\r' | grep -v '\.obj$'; then exit 1; fi
    gcc -c -I"$prefix/include" "${./compile.c}" -o compile.o
    g++ compile.o -L"$prefix/lib" -lshaderc_combined -o compile.exe
    ./compile.exe good.frag
    if ./compile.exe wrong.frag > compile.said; then exit 1; fi
    grep "^wrong.frag:2: error: 'y'" compile.said
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://github.com/google/shaderc";
    description = "Collection of tools and libraries for shader compilation";
    group = "Build tools";
    mainProgram = "glslc";
  };
}
