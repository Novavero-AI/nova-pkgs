# The packages of nova-pkgs-unstable.json, which lists what a project can add
# from nova-pkgs-unstable: each package the public cache serves
# (package-names.nix), but for winpthreads, which no project adds.  A package
# needs a version, a meta.description and a meta.group to be listed, so one that
# lacks any of them fails the evaluation.
#
#   pkgs   the package set the entries are read from
{
  pkgs ? import ../default.nix { },
}:
let
  # What a list of the packages is divided into.  Build tools are the packages a
  # project runs while it is built, which go in its nativeBuildInputs.
  groups = [
    "Build tools"
    "Games and graphics"
    "Libraries"
    "Programs"
  ];

  entry =
    name:
    let
      package = pkgs.${name};
      meta = package.meta or { };
      required =
        what: set:
        set.${what} or (throw "ci/channel.nix: ${name} has no ${what} to list it with");
      group = required "group" meta;
    in
    {
      inherit name;
      value = {
        version = required "version" package;
        description = required "description" meta;
        group =
          if builtins.elem group groups then
            group
          else
            throw "ci/channel.nix: ${name} is of the group ${group}, which is none of ${builtins.concatStringsSep ", " groups}";
      }
      // builtins.intersectAttrs {
        homepage = null;
        mainProgram = null;
      } meta;
    };

  # winpthreads is a part of the Rust toolchain, which rustPlatform gives
  # every build of its own.
  listed = builtins.filter (name: name != "mingw-w64-pthreads") (import ./package-names.nix);
in
builtins.listToAttrs (map entry listed)
