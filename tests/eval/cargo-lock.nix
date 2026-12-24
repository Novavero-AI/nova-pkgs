# rustPlatform.importCargoLock over the locks of tests/ladder/cargo-locks: it
# fetches each crates.io crate the lock names, from the host cargo downloads
# from and at the checksum the lock records, and none for the workspace's own
# packages; it hands the vendor script each crate's archive, directory
# and checksum in the lock's order; and it hands vendor-git.sh each git
# repository, whose tree it fetches only when the crates of one are read, which
# nothing here does.  What it refuses is checked by tests/messages.sh.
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

  "a crate from git is no archive, and vendor-git.sh is handed its repository once, with what the lock asks for in it" = {
    expr =
      let
        vendored = importCargoLock { lockFile = lock "git"; };
      in
      {
        archives = map (fetch: fetch.name) vendored.srcs;
        script = baseNameOf (builtins.elemAt vendored.args 1);
        inherit (vendored) gitSources;
      };
    expected = {
      archives = [ "crate-itoa-1.0.19.tar.gz" ];
      script = "vendor-git.sh";
      gitSources = ''
        https://github.com/BurntSushi/bstr
        https://github.com/BurntSushi/memchr rev 89abcdef
        https://github.com/rust-lang/regex branch feature%2Fbytes
      '';
    };
  };

  "a branch that a lock before version 4 states as it is is encoded as a later one's" = {
    expr = (importCargoLock { lockFile = lock "git-v3"; }).gitSources;
    expected = "https://github.com/BurntSushi/bstr branch feature/100%25\n";
  };

  "a lock with no git repository leaves them out of its derivation" = {
    expr =
      let
        vendored = importCargoLock { lockFile = lock "mixed"; };
      in
      {
        script = baseNameOf (builtins.elemAt vendored.args 1);
        hasRepositories = vendored ? gitSources;
        inherit (vendored) passAsFile;
      };
    expected = {
      script = "vendor.sh";
      hasRepositories = false;
      passAsFile = [ "crates" ];
    };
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
}
