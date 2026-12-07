# The seed stdenv, read back as the build driver reads it: what the stdenv
# and GNU Hello built with it, tests/ladder/seed-stdenv.nix's hello, add to
# the closure of the tools it is made of, busybox-w32, GNU make and
# tinycc-native.  The one leaf it adds is hello's archive, and it reads no
# input source but the stdenv's own files and what evaluation writes as text.
# The leaves of hello's whole closure are the seed and the sources the ladder
# fetches; MinGW-w64's files there are the five mingw-w64-crt sources
# busybox-w32 compiles and the declarations its compat headers and the
# stdenv's sdkddkver.h transcribe.
{ dump }:
let
  runTests = import ../lib/run-tests.nix;
  g = import ../lib/graph.nix { inherit dump; };

  helloArchive = "hello-2.12.3.tar.gz";
  toolRoots = [
    "pkgs.busybox-w32"
    "pkgs.gnumake"
    "pkgs.tinycc-native.compiler"
    "pkgs.tinycc-native.libs"
  ];
  seedHello = "seed-stdenv.hello";

  # stage0-pe32's seed and sources, Mes and NYACC, janneke's TinyCC and
  # TinyCC's own, GNU make, busybox-w32 and the mingw-w64-crt sources it
  # compiles, and hello.
  closureLeaves = [
    "hex0-seed.exe"
    "stage0-pe32-a81c837.tar.gz"
    "M2-Planet-ee0bf91.tar.gz"
    "M2libc-ef9dfc2.tar.gz"
    "mescc-tools-578ac99.tar.gz"
    "mescc-tools-extra-d1d8146.tar.gz"
    "mes-77ff40b.tar.gz"
    "nyacc-1.09.1.tar.gz"
    "tinycc-ea3900f6d5e71776c5cfabcabee317652e3a19ee.tar.gz"
    "tinycc-cb41cbfe717e4c00d7bb70035cda5ee5f0ff9341.tar.gz"
    "make-4.4.1.tar.gz"
    "busybox-w32-FRP-6354-g5f09fb446.tgz"
    "getopt.c"
    "mempcpy.c"
    "mingw_usleep.c"
    "strtok_r.c"
    "msvcr80plus_ftruncate64.c"
    helloArchive
  ];
in
runTests (
  g.rung {
    before = toolRoots;
    roots = [ seedHello ];
    titles = {
      names = "derivations added";
      platform = "every derivation it adds but the fetch is i686-windows";
      leaves = "the one leaf it adds is hello's archive, fetched fixed-output";
      copied = "it reads no input source but what evaluation writes as text and the stdenv's own files";
    };
    names = [
      helloArchive
      "busybox-w32-FRP-6354-g5f09fb446-applets"
      "hello"
    ];
    leaves = [ helloArchive ];
    copied = [
      "applet.c"
      "config.site"
      "include"
      "setup.sh"
    ];
    texts = [ "busybox-w32-applets.sh" ];
  }
  // {
    "the leaves of hello's closure are the seed and the ladder's sources, all fetched fixed-output" = {
      expr = g.leavesOf (g.needed [ seedHello ]);
      expected = {
        names = g.sorted closureLeaves;
        allFixedFetches = true;
      };
    };
  }
)
