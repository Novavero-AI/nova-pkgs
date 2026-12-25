# A look at a Cargo project: which libraries and programs its build scripts
# need, for a program that writes its recipe.
#
#   import ./cargo-look.nix { version = 1; recipe = derivation; finders = [ "pkg-config" ]; }
#
# The recipe is a derivation of the project by pkgs.rustPlatform.buildRustPackage
# that has pkgs.pkg-config in nativeBuildInputs.  The look is that derivation with
# a cargo that runs the build scripts that are built from one of the crates finders
# names, and those of the project's own packages, and keeps what they need
# (cargo-look.sh).  So they have the inputs and the environment of the recipe, but
# with PROFILE=debug and OPT_LEVEL=0, since the project is checked and not built.
# The answer is a set:
#
#   refusal  why there is none, or
#   names    the package of each name of a library, in the sets cmake, pkg-config
#            and link, and of a program, in the set program, and
#   asked and stopped
#            the text of the files that cargo-look.sh writes
#
# A released nova-nix asks for the version that it reads.  This set answers
# each version that one asks for, or refuses it, so an answer of a version keeps
# its form.
{
  version,
  recipe,
  finders,
}:
let
  names = builtins.fromJSON (builtins.readFile ../pkgs/library-names.json);
  look = recipe.overrideAttrs (old: {
    name = "cargo-look";
    inherit finders;
    standIn = ./cargo-look.c;
    compilersStandIn = ./cargo-look-compilers.c;
    neededUnits = ./cargo-look.awk;
    programs = builtins.attrNames names.program;
    libraries = builtins.attrNames names.pkg-config;
    buildPhase = "source \"${./cargo-look.sh}\"\n" + old.buildPhase;
    installPhase = "cp -r \"$kept\" \"$out\"";
    doCheck = false;
    dontFixup = true;
  });
  text = file: builtins.unsafeDiscardStringContext (builtins.readFile "${look}/${file}");
in
if version != 1 then
  { refusal = "the package set answers version 1 of a look at a Cargo project, and this nova-nix asks for version ${toString version}"; }
else
  {
    inherit names;
    asked = text "asked";
    stopped = text "stopped";
  }
