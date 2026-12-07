# rustPlatform.importCargoLock over the locks of tests/ladder/cargo-locks: it
# fetches each crates.io crate the lock names, from the host cargo downloads
# from and at the checksum the lock records, and none for the workspace's own
# packages; it hands the vendor script each crate's archive, directory and
# checksum in the lock's order; and a crate from a git repository, or one
# with no checksum, is refused.  The messages of the refusals are checked by
# tests/messages.sh.
let
  runTests = import ../lib/run-tests.nix;
  pkgs = import ../.. { };
  inherit (pkgs.rustPlatform) importCargoLock;

  lock = name: ../ladder/cargo-locks + "/${name}.lock";

  # The registry packages of mixed.lock, in its order.
  crates = [
    {
      name = "itoa";
      version = "1.0.19";
      checksum = "3bd1574e617a9a6c1f8f8181bd7e841e1f20e4277607ef28945765188d6284d4";
    }
    {
      name = "memchr";
      version = "2.8.3";
      checksum = "cf8baf1c55e62ffcace7a9f06f4bd9cd3f0c4beb022d3b367256b91b87513d98";
    }
  ];

  # The fetch of a crate: the archive crates.io serves at the checksum the
  # lock records.
  archiveOf =
    crate:
    pkgs.fetchurl {
      name = "crate-${crate.name}-${crate.version}.tar.gz";
      url = "https://static.crates.io/crates/${crate.name}/${crate.version}/download";
      sha256 = crate.checksum;
    };

  refused = name: !(builtins.tryEval (importCargoLock { lockFile = lock name; }).crates).success;
in
runTests {
  "each crates.io crate is fetched from the host cargo downloads from, at the SHA-256 its lock entry records, and the workspace's own package is not fetched" = {
    expr = map (fetch: {
      inherit (fetch)
        name
        url
        outputHashAlgo
        outputHash
        ;
    }) (importCargoLock { lockFile = lock "mixed"; }).srcs;
    expected = map (crate: {
      name = "crate-${crate.name}-${crate.version}.tar.gz";
      url = "https://static.crates.io/crates/${crate.name}/${crate.version}/download";
      outputHashAlgo = "sha256";
      outputHash = crate.checksum;
    }) crates;
  };

  "the vendor script is handed each crate's archive, directory and checksum, in the lock's order" = {
    expr = (importCargoLock { lockFile = lock "mixed"; }).crates;
    expected = builtins.concatStringsSep "" (
      map (crate: "${archiveOf crate} ${crate.name}-${crate.version} ${crate.checksum}\n") crates
    );
  };

  "a lock of the workspace's own packages fetches and lists nothing" = {
    expr =
      let
        vendored = importCargoLock { lockFile = lock "local"; };
      in
      {
        fetches = vendored.srcs;
        inherit (vendored) crates;
      };
    expected = {
      fetches = [ ];
      crates = "";
    };
  };

  "a crate from a git repository is refused, naming it and its source" = {
    expr = refused "git";
    expected = true;
  };

  "a registry crate with no checksum is refused, naming it" = {
    expr = refused "unchecked";
    expected = true;
  };
}
