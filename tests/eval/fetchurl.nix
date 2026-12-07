# The package set's fetchurl: the mirror:// scheme, which the derivation
# records expanded, so that a change to mirrors.nix or to the expansion moves
# every drvPath built on it.  The messages of the refusals are checked by
# tests/messages.sh.
let
  runTests = import ../lib/run-tests.nix;
  fetchurl = import ../../pkgs/build-support/fetchurl;

  sha256 = "0d5f60154382fee10b114a1c34e785d8b1f492073ae2d3a6f7b147687b366aa0";

  # The gnu list of mirrors.nix without its ftp:// host, in nixpkgs' order.
  gnuHosts = [
    "https://ftpmirror.gnu.org/"
    "https://ftp.nluug.nl/pub/gnu/"
    "https://mirrors.kernel.org/gnu/"
    "https://mirror.ibcp.fr/pub/gnu/"
    "https://mirror.dogado.de/gnu/"
    "https://mirror.tochlab.net/pub/gnu/"
    "https://ftp.gnu.org/pub/gnu/"
  ];

  refused = args: !(builtins.tryEval (builtins.deepSeq (fetchurl args).urls true)).success;
in
runTests {
  "mirror://gnu expands to the https hosts of mirrors.nix, in nixpkgs' order" = {
    expr = (fetchurl {
      url = "mirror://gnu/hello/hello-2.12.3.tar.gz";
      inherit sha256;
    }).urls;
    expected = map (host: host + "hello/hello-2.12.3.tar.gz") gnuHosts;
  };

  "a plain URL in urls passes through beside an expanded one" = {
    expr = (fetchurl {
      urls = [
        "https://example.invalid/sed-4.10.tar.xz"
        "mirror://gnu/sed/sed-4.10.tar.xz"
      ];
      inherit sha256;
    }).urls;
    expected = [ "https://example.invalid/sed-4.10.tar.xz" ] ++ map (host: host + "sed/sed-4.10.tar.xz") gnuHosts;
  };

  "an unknown mirror site is an eval error naming the recipe's URL" = {
    expr = refused {
      url = "mirror://nope/x";
      inherit sha256;
    };
    expected = true;
  };

  "a mirror URL with no path is an eval error" = {
    expr = refused {
      url = "mirror://gnu";
      inherit sha256;
    };
    expected = true;
  };
}
