# Everything stage0-pe32's chain and mescc-tools-extra read: the seed, and
# five repositories at the commits stage0-pe32 pins.  Each repository value is
# the root of its tree in the store, so a step names a file as
# "${M2libc}/x86/x86_defs.M1", the path the .cmd reaches it by.  srcs is what
# is fetched to make them: the seed and the five archives.
#
# A GitHub archive leaves submodules out, so stage0-pe32's tree has M2-Planet/,
# M2libc/, mescc-tools/ and mescc-tools-extra/ as empty directories, and each
# is fetched at the commit stage0-pe32 records for it (`git submodule
# status`).  Moving the pin is the stage0-pe32 commit, those submodule commits,
# the sha256 of each archive and of the seed, the archive names the test
# suite's stage0-pe32 group expects, and the link hashes
# tests/stage0-windows.sh compares against, which stage0-pe32's own CI prints
# for the new commit.
{ fetchurl, unusedPrebuilt }:
let
  stage0-pe32Rev = "bf8befe55c730da384ba7bf1a3eb6ec63e1a538d";

  # GitHub's archive of one commit, fetched and unpacked.  The archive holds a
  # single directory, <repo>-<rev>, which is root.  The sha256 is of the
  # archive's bytes, which GitHub generates from the commit.
  fromGitHub =
    {
      owner,
      repo,
      rev,
      sha256,
    }:
    let
      name = "${repo}-${builtins.substring 0 7 rev}";
      archive = fetchurl {
        # builtin:unpack chooses its decompressor by this suffix.
        name = "${name}.tar.gz";
        url = "https://github.com/${owner}/${repo}/archive/${rev}.tar.gz";
        inherit sha256;
      };
      # builtin:unpack leaves out the members omit names: the prebuilt
      # files ci/unused-prebuilt.json lists in the archive, which
      # no step uses.
      tree = derivation {
        inherit name;
        system = "builtin";
        builder = "builtin:unpack";
        srcs = [ archive ];
        omit = unusedPrebuilt archive;
      };
    in
    {
      inherit archive;
      root = "${tree}/${repo}-${rev}";
    };

  # The one binary the chain starts from, 1,623 bytes of PE32 i386.  It is
  # also in stage0-pe32's tree, and is fetched on its own so that the trust
  # anchor is pinned by its own hash, which is also the hash hex0 has to
  # reproduce.
  seed = fetchurl {
    name = "hex0-seed.exe";
    url = "https://raw.githubusercontent.com/Novavero-AI/stage0-pe32/${stage0-pe32Rev}/bootstrap-seeds/PE32/i386/hex0-seed.exe";
    sha256 = "b9db7be0fed7770be9fca46b7aa551b611fc60eaf1112a053531aae14aa46742";
  };

  repositories = {
    stage0-pe32 = fromGitHub {
      owner = "Novavero-AI";
      repo = "stage0-pe32";
      rev = stage0-pe32Rev;
      sha256 = "6928c8dabb5a641552b06313dd4cfe1977ee8f0d5b953d83c73427cd95ce690d";
    };

    # Upstream after release 1.13.1 with the fork's fixes, behind the fork's
    # master.
    # Upstream's master scales pointer arithmetic by the target's size, which
    # no release has yet, and GNU Mes, which scales its own for the released
    # behaviour, runs out of memory under it.  The pin moves to the fork's
    # merge of the first release with that change once Mes supports it.
    M2-Planet = fromGitHub {
      owner = "Novavero-AI";
      repo = "M2-Planet";
      rev = "ee0bf91eb02390c2d40bd85379113e524f0c752b";
      sha256 = "1c68e8fe603e28fb40aa0c9accf3e4d690d1b9a35f154ae2d83f9278a060b1d3";
    };

    M2libc = fromGitHub {
      owner = "Novavero-AI";
      repo = "M2libc";
      rev = "2b273e8d58633f2250efe02292175e8cef5e3a26";
      sha256 = "c8949410d92bbaeee650166062db5e7b0075e24ff1986f3a804b59ef36dca3b4";
    };

    mescc-tools = fromGitHub {
      owner = "Novavero-AI";
      repo = "mescc-tools";
      rev = "6b24c9511e58a9041ed76fc8225d5a847818bd0a";
      sha256 = "92ec7263eb9ff07dd30d7bfbd8f9e69d992bc2163f82158eec154ea94ef8bf81";
    };

    # Upstream's, unforked: stage0-pe32 vendors it with nothing on top.  Its
    # own M2libc submodule is not fetched; its programs compile against the
    # fork above, as mescc-tools' do.
    mescc-tools-extra = fromGitHub {
      owner = "oriansj";
      repo = "mescc-tools-extra";
      rev = "c0f1815f7207f2bc105260aa8e23649e78bd3324";
      sha256 = "a813f558e90ff29d48e323b6a0a62af22c82c7d7208f2c2bdb1ed46c32183d3f";
    };
  };
in
builtins.mapAttrs (_name: repository: repository.root) repositories
// {
  inherit seed;

  # What the chain fetches: the seed and each repository's archive.
  srcs = [ seed ] ++ map (repository: repository.archive) (builtins.attrValues repositories);
}
