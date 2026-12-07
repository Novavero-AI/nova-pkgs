# The package set's fetchurl against upstream Nix's <nix/fetchurl.nix>: the
# mirror interface is Nova's own, and a derivation it makes for a plain URL or
# a one-URL list still has the identity upstream's gives, so that a source
# fetched by either is one store path.  Each case is true where it holds and
# fails an assertion where it does not; tests/parity.sh evaluates every case
# in nova-nix and in upstream Nix, whose <nix/fetchurl.nix> is the one being
# matched.
let
  fetchurl = import ../../pkgs/build-support/fetchurl;
  upstream = import <nix/fetchurl.nix>;
  url = "https://example.org/source.tar.gz";
  urls = [
    url
    "https://mirror.example.org/source.tar.gz"
  ];
  sha256 = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824";
  hash = "sha256-LPJNul+wow4m6DsqxbninhsWHlwfp0JecwQzYpOLmCQ=";
  original = upstream { inherit url sha256; };
  rejects = args: !(builtins.tryEval (fetchurl args).outPath).success;
in
{
  legacy =
    assert (fetchurl { inherit url sha256; }).drvPath == original.drvPath;
    true;
  sha256 =
    assert (fetchurl { inherit urls sha256; }).outPath == original.outPath;
    true;
  sri =
    assert (fetchurl { inherit urls hash; }).outPath == original.outPath;
    true;
  order =
    assert (fetchurl { inherit urls sha256; }).urls == urls;
    true;
  invalidUrls =
    assert builtins.all (invalid: rejects { inherit sha256; urls = invalid; }) [
      [ ]
      url
      [ "" ]
      [
        url
        1
      ]
      [ "https://example.org/has space" ]
      [ "https://example.org/has\nnewline" ]
      [ "https://example.org/one\ntwo\nthree" ]
      [ "https://example.org/one\r\ntwo" ]
    ];
    true;
  invalidHashes =
    assert builtins.all rejects [
      { inherit urls; }
      { inherit urls sha256 hash; }
    ];
    true;
  escapedUrl =
    assert
      (fetchurl {
        name = "escaped-url";
        urls = [ "https://example.org/has%20space" ];
        inherit sha256;
      }).outPath == (upstream {
        name = "escaped-url";
        url = "https://example.org/has%20space";
        inherit sha256;
      }).outPath;
    true;
  unicodeUrl =
    let
      unicode = builtins.fromJSON "\"https://example.org/has\\u00a0space\"";
      expected = upstream {
        name = "unicode-url";
        url = unicode;
        inherit sha256;
      };
    in
    assert
      (fetchurl {
        name = "unicode-url";
        urls = [ unicode ];
        inherit sha256;
      }).outPath == expected.outPath;
    true;
}
