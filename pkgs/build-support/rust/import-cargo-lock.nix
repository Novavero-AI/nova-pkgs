# importCargoLock { lockFile }: the crates a Cargo.lock names, as cargo
# directory sources that replace the ones they come from, so that cargo build
# --frozen finds every crate in the store and fetches nothing.
#
# The lock is read as data, with builtins.fromTOML.  A crate of crates.io is
# fetched from the host cargo downloads from at the checksum the lock records,
# which is the SHA-256 of the archive, so the fetch is fixed-output.  A crate
# from a git repository is in the tree of the commit the lock records, which
# builtins.fetchGit takes with the git on PATH while the recipe is evaluated:
# the lock has no checksum of the tree, and the commit names its content.  A
# package with no source is one of the workspace's own, which the build compiles
# from its source tree.  A crate from another registry is refused.
#
# ./vendor.sh unpacks the crates of crates.io into one directory and writes the
# cargo configuration that names it, and ./vendor-git.sh, which runs it where
# the lock names a git repository, adds the crates of those.  The output is
#
#   <name>-<version>/          each crate of crates.io
#   git-<n>/<name>-<version>/  each crate of the <n>th git repository
#   .cargo/config.toml         the source replacements
#   Cargo.lock                 the lock they are those of
#
# build-rust-package.nix copies the configuration into a build, where it names
# the crates by their store path, and compares the lock with the one in the
# build's source.  The derivation carries the archives of crates.io's crates as srcs,
# which ci/sources.nix collects.
{ busybox-w32, fetchurl }:
{ lockFile }:
let
  lock = builtins.fromTOML (builtins.readFile lockFile);

  cratesIo = "registry+https://github.com/rust-lang/crates.io-index";

  # A git source: the URL, what Cargo.toml asks for in the repository, and the
  # commit that is.
  gitSource = builtins.match "git\\+([^?#]+)([?](branch|tag|rev)=([^#]+))?#([0-9a-f]+)";

  fetched = builtins.filter (package: package ? source) (lock.package or [ ]);
  isGit = package: gitSource package.source != null;

  crateOf =
    package:
    let
      directory = "${package.name}-${package.version}";
    in
    if package.source != cratesIo then
      throw "importCargoLock: ${directory} comes from ${package.source}, and only crates.io and git repositories are supported"
    else if !(package ? checksum) then
      throw "importCargoLock: ${directory} has no checksum in the lock"
    else
      {
        inherit directory;
        inherit (package) checksum;
        archive = fetchurl {
          name = "crate-${directory}.tar.gz";
          url = "https://static.crates.io/crates/${package.name}/${package.version}/download";
          sha256 = package.checksum;
        };
      };

  crates = map crateOf (builtins.filter (package: !(isGit package)) fetched);

  # The packages of each git source, whose order in the list is the number
  # vendor-git.sh knows the source by.
  repositories = builtins.attrValues (builtins.groupBy (package: package.source) (builtins.filter isGit fetched));

  # A lock states a branch or a tag percent-encoded from version 4 on.  The
  # script decodes it, so an earlier lock's % is encoded for it.
  encoded = value: if (lock.version or 1) >= 4 then value else builtins.replaceStrings [ "%" ] [ "%25" ] value;

  sourceLine =
    packages:
    let
      source = gitSource (builtins.head packages).source;
      kind = builtins.elemAt source 2;
    in
    builtins.head source + (if kind == null then "" else " ${kind} ${encoded (builtins.elemAt source 3)}") + "\n";

  crateLines =
    number: packages:
    let
      source = gitSource (builtins.head packages).source;
      # cargo builds a repository with its submodules.  Nothing here reads the
      # commits before this one.
      tree = builtins.fetchGit {
        url = builtins.head source;
        rev = builtins.elemAt source 4;
        shallow = true;
        submodules = true;
      };
    in
    map (package: "${toString number} ${tree} ${package.name} ${package.version}\n") packages;

  # What a lock with no git repository leaves out of its derivation, so that
  # the support for them changes no store path of such a lock.
  git = {
    vendor = ./vendor.sh;
    findCrate = ./find-crate.sh;
    gitSources = builtins.concatStringsSep "" (map sourceLine repositories);
    gitCrates = builtins.concatStringsSep "" (
      builtins.concatLists (
        builtins.genList (index: crateLines (index + 1) (builtins.elemAt repositories index)) (
          builtins.length repositories
        )
      )
    );
    passAsFile = [
      "crates"
      "gitSources"
      "gitCrates"
    ];
  };
in
derivation (
  {
    name = "vendor";
    system = "x86_64-windows";
    builder = "${busybox-w32}/bin/busybox.exe";
    args = [
      "sh"
      (if repositories == [ ] then ./vendor.sh else ./vendor-git.sh)
    ];
    inherit lockFile;
    # One line for each crate, passed as a file because a Windows environment
    # variable holds 32767 characters at most.
    crates = builtins.concatStringsSep "" (
      map (crate: "${crate.archive} ${crate.directory} ${crate.checksum}\n") crates
    );
    passAsFile = [ "crates" ];
  }
  // (if repositories == [ ] then { } else git)
)
// {
  srcs = map (crate: crate.archive) crates;
}
