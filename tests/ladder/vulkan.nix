# The Vulkan packages, as CMake projects use them (vulkan.sh).  Each check
# forbids substitutes, as the checks kaem builds do (see check.nix), so the
# stdenv builds it on every run.
#
# Each is a program that cmake builds, in Makefiles, and with ninja under the
# name's -ninja.  headers takes the headers' own CMake package and prints the
# version they are of.
let
  pkgs = import ../.. { };
  inherit (pkgs) stdenv;

  program =
    name:
    {
      buildInputs,
      ninja ? false,
    }:
    stdenv.mkDerivation {
      name = "vulkan-${name}${if ninja then "-ninja" else ""}";
      src = ./vulkan;
      allowSubstitutes = false;
      nativeBuildInputs = [ pkgs.cmake ] ++ (if ninja then [ pkgs.ninja ] else [ ]);
      inherit buildInputs;
      cmakeFlags = [ "-DPROGRAM=${name}" ];
    };

  programs = {
    headers = {
      buildInputs = [ pkgs.vulkan-headers ];
    };
  };
in
builtins.mapAttrs program programs
// builtins.listToAttrs (
  map (name: {
    name = "${name}-ninja";
    value = program name (programs.${name} // { ninja = true; });
  }) (builtins.attrNames programs)
)
