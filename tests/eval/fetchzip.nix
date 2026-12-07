# The package set's fetchzip: the derivation it makes for builtin:fetchzip,
# the output path nixpkgs' fetchzip gives the same tree, and what it refuses.
# The messages of the refusals are checked by tests/messages.sh.
let
  runTests = import ../lib/run-tests.nix;
  fetchzip = import ../../pkgs/build-support/fetchzip;

  url = "https://example.invalid/pkg.zip";
  sha256 = "0d5f60154382fee10b114a1c34e785d8b1f492073ae2d3a6f7b147687b366aa0";

  # The same digest as an SRI hash.
  sri = "sha256-DV9gFUOC/uELEUocNOeF2LH0kgc64tOm97FHaHs2aqA=";

  # The hash of a tree, and the path nixpkgs' fetchzip gives a tree of that
  # hash, whatever the URL: the store path of a recursive sha256 fixed output,
  # which is the "source" path of that hash (the fingerprint
  # source:sha256:<hash>:/nix/store:source).  The hash is SHA-256 of the text
  # "any tree".
  treeHash = "44fc0c8d94deb17a0d5d191fae096f2eae06145859393f38ffd46ed58e833568";
  treePath = "/nix/store/5liw709sp08yhq1prq7ksav1fn04wvn3-source";

  gnuHosts = [
    "https://ftpmirror.gnu.org/"
    "https://ftp.nluug.nl/pub/gnu/"
    "https://mirrors.kernel.org/gnu/"
    "https://mirror.ibcp.fr/pub/gnu/"
    "https://mirror.dogado.de/gnu/"
    "https://mirror.tochlab.net/pub/gnu/"
    "https://ftp.gnu.org/pub/gnu/"
  ];

  # What builtin:fetchzip reads from the derivation.
  attributes =
    args:
    let
      drv = fetchzip args;
    in
    {
      inherit (drv)
        builder
        system
        outputHashMode
        outputHashAlgo
        outputHash
        name
        urls
        ;
      stripRoot = drv.stripRoot;
    };

  refused = args: !(builtins.tryEval (fetchzip args).name).success;
in
runTests {
  "a URL and a hash make the derivation builtin:fetchzip runs, a recursive sha256 of the tree, named source, its root stripped" = {
    expr = attributes { inherit url sha256; };
    expected = {
      builder = "builtin:fetchzip";
      system = "builtin";
      outputHashMode = "recursive";
      outputHashAlgo = "sha256";
      outputHash = sha256;
      stripRoot = true;
      name = "source";
      urls = [ url ];
    };
  };

  "stripRoot false, a name and an ordered list of URLs are carried" = {
    expr = attributes {
      urls = [
        "https://a.invalid/x.zip"
        "https://b.invalid/x.zip"
      ];
      name = "x-1.0";
      stripRoot = false;
      inherit sha256;
    };
    expected = {
      builder = "builtin:fetchzip";
      system = "builtin";
      outputHashMode = "recursive";
      outputHashAlgo = "sha256";
      outputHash = sha256;
      stripRoot = false;
      name = "x-1.0";
      urls = [
        "https://a.invalid/x.zip"
        "https://b.invalid/x.zip"
      ];
    };
  };

  "an SRI hash is the output hash as it is, with no algorithm beside it" = {
    expr = attributes { inherit url; hash = sri; };
    expected = {
      builder = "builtin:fetchzip";
      system = "builtin";
      outputHashMode = "recursive";
      outputHashAlgo = "";
      outputHash = sri;
      stripRoot = true;
      name = "source";
      urls = [ url ];
    };
  };

  "the output path is the one nixpkgs' fetchzip gives a tree of that hash, whatever the URL" = {
    expr = builtins.unsafeDiscardStringContext (fetchzip {
      inherit url;
      sha256 = treeHash;
    }).outPath;
    expected = treePath;
  };

  "an extension, which nixpkgs passes to its unpack hooks, changes nothing" = {
    expr =
      (fetchzip {
        inherit url sha256;
        extension = "zip";
      }).drvPath == (fetchzip { inherit url sha256; }).drvPath;
    expected = true;
  };

  "a mirror URL expands as fetchurl expands it, to the https hosts in nixpkgs' order" = {
    expr =
      (fetchzip {
        url = "mirror://gnu/hello/hello.zip";
        inherit sha256;
      }).urls;
    expected = map (host: host + "hello/hello.zip") gnuHosts;
  };

  "fetchzip refuses a URL and a list of URLs together" = {
    expr = refused {
      inherit url sha256;
      urls = [ "https://b.invalid/x.zip" ];
    };
    expected = true;
  };

  "fetchzip refuses no URL" = {
    expr = refused { inherit sha256; };
    expected = true;
  };

  "fetchzip refuses an unknown mirror site, naming the URL" = {
    expr = refused {
      url = "mirror://nope/x";
      inherit sha256;
    };
    expected = true;
  };

  "fetchzip refuses a mirror URL with no path" = {
    expr = refused {
      url = "mirror://gnu";
      inherit sha256;
    };
    expected = true;
  };

  "fetchzip refuses an ftp URL, which the HTTP client behind it cannot read" = {
    expr = refused {
      url = "ftp://example.invalid/pkg.zip";
      inherit sha256;
    };
    expected = true;
  };

  "fetchzip refuses a URL with whitespace in it" = {
    expr = refused {
      url = "https://example.invalid/a b.zip";
      inherit sha256;
    };
    expected = true;
  };

  "fetchzip refuses a stripRoot that is no boolean, as nixpkgs' conditional on it does" = {
    expr = refused {
      inherit url sha256;
      stripRoot = "true";
    };
    expected = true;
  };

  "fetchzip refuses both a sha256 and a hash" = {
    expr = refused {
      inherit url sha256;
      hash = sri;
    };
    expected = true;
  };

  "fetchzip refuses neither a sha256 nor a hash" = {
    expr = refused { inherit url; };
    expected = true;
  };
}
