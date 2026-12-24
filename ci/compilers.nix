# The compilers of nova-pkgs-unstable.json: the version of each a project
# builds with through nova-pkgs-unstable, which its own recipe does not name.
#
#   pkgs   the package set the versions are read from
{
  pkgs ? import ../default.nix { },
}:
let
  # The name of each compiler's derivation ends in the compiler's version.
  versionOf =
    compiler:
    let
      inherit (builtins.parseDrvName compiler.name) version;
    in
    if version == "" then
      throw "ci/compilers.nix: ${compiler.name} names no version to list it with"
    else
      version;
in
{
  gcc = versionOf pkgs.stdenv.cc;
  rustc = versionOf pkgs.rustPlatform.rustc;
}
