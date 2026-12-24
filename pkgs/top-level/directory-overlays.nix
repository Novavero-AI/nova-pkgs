# Overlays of the packages the set finds by directory: one attribute for each
# <pname>/package.nix, called with the final set.
#
#   byName   pkgs/by-name/<shard>/<pname>, the packages.  by-name is sharded
#            to keep any one directory small, so the shard is a storage
#            detail and must not show up as an attribute.
#   ladder   pkgs/ladder/<pname>, the seed ladder's rungs.
let
  # readDir answers name -> type, and every entry at each level is a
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
    map (name: {
      inherit name;
      path = dir + "/${name}";
    }) (builtins.filter (name: entries.${name} == "directory") (builtins.attrNames entries));

  packagesOf =
    final: directories:
    builtins.listToAttrs (
      map (directory: {
        inherit (directory) name;
        value = final.callPackage (directory.path + "/package.nix") { };
      }) directories
    );
in
{
  byName =
    final: _prev:
    packagesOf final (
      builtins.concatMap (shard: subdirectories shard.path) (subdirectories ../by-name)
    );

  ladder = final: _prev: packagesOf final (subdirectories ../ladder);
}
