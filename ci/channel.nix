# The packages of nova-pkgs-unstable.json, which lists what a project can add
# from nova-pkgs-unstable: each package the public cache serves
# (package-names.nix), but for those no project adds.  A package needs a
# version and a meta.description to be listed, so one that lacks either fails
# the evaluation.
#
#   pkgs   the package set the entries are read from
{
  pkgs ? import ../default.nix { },
}:
let
  # The examples, and winpthreads, which is a part of the Rust toolchain.
  unlisted = [
    "greeter"
    "greeter-cmake"
    "greeter-cmake-ninja"
    "libgreet"
    "libgreet-cmake"
    "mingw-w64-pthreads"
    "zdemo"
  ];

  entry =
    name:
    let
      package = pkgs.${name};
      meta = package.meta or { };
      required =
        what: set:
        set.${what} or (throw "ci/channel.nix: ${name} has no ${what} to list it with");
    in
    {
      inherit name;
      value = {
        version = required "version" package;
        description = required "description" meta;
      }
      // builtins.intersectAttrs {
        homepage = null;
        mainProgram = null;
      } meta;
    };

  listed = builtins.filter (name: !(builtins.elem name unlisted)) (import ./package-names.nix);
in
builtins.listToAttrs (map entry listed)
