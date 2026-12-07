# An overlay of the packages in pkgs/by-name: one attribute for each
# <shard>/<pname>/package.nix, called with the final set.
#
# by-name is sharded to keep any one directory small, so the two levels are
# walked directly here: the shard is a storage detail and must not show up
# as an attribute.
final: _prev:
let
  root = ../by-name;

  # readDir answers name -> type, and every entry at both levels is a
  # directory by construction.  Reading the type it already returned is
  # what keeps a stray file from being taken for a shard or a package:
  # unfiltered, an editor swapfile or a .DS_Store is opened as a directory
  # and takes the whole set down with "inappropriate type", rather than
  # being passed over.
  subdirectories =
    dir:
    let
      entries = builtins.readDir dir;
    in
    builtins.filter (name: entries.${name} == "directory") (builtins.attrNames entries);

  inShard =
    shard:
    map (pname: {
      name = pname;
      value = final.callPackage (root + "/${shard}/${pname}/package.nix") { };
    }) (subdirectories (root + "/${shard}"));
in
builtins.listToAttrs (builtins.concatMap inShard (subdirectories root))
