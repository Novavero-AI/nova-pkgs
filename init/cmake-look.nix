# A look at a CMake project: what CMake says of it, for a program that writes
# its recipe.
#
#   import ./cmake-look.nix { version = 1; recipe = derivation; }
#
# The recipe is a derivation of the project by pkgs.stdenv.mkDerivation.  The
# look is that derivation with a configure phase that keeps what CMake says
# (cmake-look.sh) and nothing after it, so CMake has the inputs, the flags and
# the downloads of the recipe.  The answer is a set:
#
#   refusal  why there is none, or
#   names    the package of each name that a project gives a library, in the
#            sets cmake, pkg-config and link, or null where CMake finds the
#            library with the toolchain alone, and of each program, in the set
#            program, and
#   files    the text of each file that cmake-look.sh writes, by its path
#
# A released nova-nix asks for the version that it reads.  This set answers
# each version that one asks for, or refuses it and names the nova-nix that is
# needed, so an answer of a version keeps its form.
{ version, recipe }:
let
  installed = builtins.fromJSON (builtins.readFile ../pkgs/library-names.json);
  look = recipe.overrideAttrs (_: {
    configurePhase = "source \"${./cmake-look.sh}\"";
    dontBuild = true;
    dontInstall = true;
    dontFixup = true;
  });
  text = path: {
    name = path;
    value = builtins.unsafeDiscardStringContext (builtins.readFile "${look}/${path}");
  };
  pathsIn = folder: builtins.attrNames (builtins.readDir "${look}/${folder}");
in
if version != 1 then
  { refusal = "the package set answers version 1 of a look at a CMake project, and this nova-nix asks for version ${toString version}"; }
else
  {
    names = installed // { cmake = import ../pkgs/find-module-names.nix // installed.cmake; };
    files = builtins.listToAttrs (
      map text (
        builtins.filter (path: path != "reply") (pathsIn "") ++ map (name: "reply/${name}") (pathsIn "reply")
      )
    );
  }
