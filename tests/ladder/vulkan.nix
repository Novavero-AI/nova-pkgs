# The Vulkan packages, as CMake projects use them (vulkan.sh).  Each check
# forbids substitutes, as the checks kaem builds do (see check.nix), so the
# stdenv builds it on every run.
#
# Each is a program that cmake builds, in Makefiles, and with ninja under the
# name's -ninja.  headers takes the headers' own CMake package and prints the
# version they are of.  loader finds Vulkan with CMake's own FindVulkan, takes
# the loader alone, whose headers come to it as a propagated input, and prints
# the version of the loader it runs with and the file Windows loaded it from.
# shaders finds glslc as a component of FindVulkan, compiles shaders with it, and
# prints what SPIRV-Tools says of them.  init-cmake.sh builds it too, by the recipe
# that init writes.
#
# pkg-config links the loader's program with what vulkan.pc says.
let
  pkgs = import ../.. { };
  inherit (pkgs) stdenv;

  program =
    name:
    {
      src ? ./vulkan,
      buildInputs,
      ninja ? false,
    }:
    stdenv.mkDerivation {
      name = "vulkan-${name}${if ninja then "-ninja" else ""}";
      inherit src;
      allowSubstitutes = false;
      nativeBuildInputs = [ pkgs.cmake ] ++ (if ninja then [ pkgs.ninja ] else [ ]);
      inherit buildInputs;
      cmakeFlags = [ "-DPROGRAM=${name}" ];
    };

  programs = {
    headers = {
      buildInputs = [ pkgs.vulkan-headers ];
    };
    loader = {
      buildInputs = [ pkgs.vulkan-loader ];
    };
    shaders = {
      src = ./init-cmake/shaders;
      buildInputs = [
        pkgs.shaderc
        pkgs.spirv-tools
        pkgs.vulkan-loader
      ];
    };
  };
in
{
  pkg-config = stdenv.mkDerivation {
    name = "vulkan-pkg-config";
    src = ./vulkan;
    allowSubstitutes = false;
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [ pkgs.vulkan-loader ];
    buildPhase = ''
      gcc -o loader.exe loader.c $(pkg-config --cflags --libs vulkan)
    '';
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp loader.exe "$prefix/bin"
    '';
  };
}
// builtins.mapAttrs program programs
// builtins.listToAttrs (
  map (name: {
    name = "${name}-ninja";
    value = program name (programs.${name} // { ninja = true; });
  }) (builtins.attrNames programs)
)
