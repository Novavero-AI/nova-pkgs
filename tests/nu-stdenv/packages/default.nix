# Each package nuStdenv builds, put to work: a build that takes the package as an
# input, runs its program on a task or links a program with its library, and
# fails unless the result is right.  tests/nu-stdenv-packages-windows.sh builds them
# all.  The checks of tests/ladder/pkg-config.nix do the same from the bash
# stdenv for the libraries they name, which has a bash build take cmake, ninja,
# pkg-config and the libraries from nuStdenv.
let
  pkgs = import ../../.. { };
  inherit (pkgs) nuStdenv;

  # The program's or the library's check, nu code, with the commands of
  # check.nu.
  check =
    name: inputs: code:
    nuStdenv.mkDerivation {
      name = "check-${name}";
      nativeBuildInputs = inputs.tools or [ ];
      buildInputs = inputs.libraries or [ ];
      src = ./src;
      allowSubstitutes = false;
      dontConfigure = true;
      dontBuild = true;
      installPhase = ''
        source ${./check.nu}
        ${code}
        "ok" | save $env.out
      '';
    };

  # A compressor: what it makes of a file is smaller, and gives the file back.
  round-trip = name: package: pack: unpack: check name { tools = [ package ]; } ''
    let text = 1..5000 | each {|n| $"line ($n mod 97)\n" } | str join
    $text | save input
    ${pack}
    ${unpack}
    expect-true "is smaller" ((ls packed | get 0.size) < (ls input | get 0.size))
    expect "gives the file back" (open --raw output) $text
  '';

  # A program of ./src linked with what pkg-config says of a module.
  links = name: package: file: module: answer: check name { tools = [ pkgs.pkg-config ]; libraries = [ package ]; } ''
    link ${file} ${module}
    expect "prints" (^./program.exe | str trim) "${answer}"
  '';
in
{
  hello = check "hello" { tools = [ pkgs.hello ]; } ''
    expect "greets" (^hello.exe | str trim) "Hello, world!"
    expect "takes a greeting" (^hello.exe --greeting=Moin | str trim) "Moin"
  '';
  sed = check "sed" { } ''
    let sed = r#'${pkgs.sed}/bin/sed.exe'#
    expect "substitutes" ("one two\n" | ^$sed "s/two/three/" | str trim) "one three"
    expect "is GNU sed 4.10" (^$sed --version | lines | first | str contains "4.10") true
  '';
  greeter = check "greeter" { tools = [ pkgs.greeter ]; } ''
    expect-true "greets" ((^greeter.exe) | str contains "Hello from libgreet")
  '';
  zdemo = check "zdemo" { tools = [ pkgs.zdemo ]; } ''
    expect-true "names zlib" ((^zdemo.exe) | str contains "1.3.2")
  '';
  greeter-cmake = check "greeter-cmake" { tools = [ pkgs.greeter-cmake ]; } ''
    expect-true "greets" ((^greeter-cmake.exe) | str contains "Hello")
  '';
  greeter-cmake-ninja = check "greeter-cmake-ninja" { tools = [ pkgs.greeter-cmake-ninja ]; } ''
    expect-true "greets" ((^greeter-cmake.exe) | str contains "Hello")
  '';
  cmake = check "cmake" { tools = [ pkgs.cmake ]; } ''
    expect-true "gives its version" ((^cmake --version) | str contains "4.5.0")
    expect "computes" (^cmake -P compute.cmake | complete | get stderr | str trim) "6 * 7 = 42"
  '';
  ninja = check "ninja" { tools = [ pkgs.ninja ]; } ''
    expect "gives its version" (^ninja --version | str trim) "1.13.2"
    ^ninja -f copy.ninja
    expect "runs a rule" (open --raw copied) (open --raw copy.ninja)
  '';
  pkg-config = check "pkg-config" { tools = [ pkgs.pkg-config ]; libraries = [ pkgs.zlib ]; } ''
    expect "finds zlib" (^pkg-config --modversion zlib | str trim) "1.3.2"
  '';

  brotli = round-trip "brotli" pkgs.brotli
    "^brotli -o packed input" "^brotli -d -o output packed";
  lz4 = round-trip "lz4" pkgs.lz4
    "^lz4 -q input packed" "^lz4 -q -d packed output";
  libdeflate = round-trip "libdeflate" pkgs.libdeflate
    "^libdeflate-gzip -c input | save packed" "mv packed packed.gz; ^libdeflate-gzip -d -k packed.gz; mv packed output; mv packed.gz packed";

  libdeflate-library = links "libdeflate-library" pkgs.libdeflate "deflate.c" "libdeflate" "libdeflate gives 1000 bytes back";
  zlib = links "zlib" pkgs.zlib "zlib.c" "zlib" "zlib gives 1000 bytes back";
  libpng = links "libpng" pkgs.libpng "png.c" "libpng" "libpng gives a 3x2 image back";
  cjson = links "cjson" pkgs.cjson "cjson.c" "libcjson" "cjson reads 42";
  pugixml = links "pugixml" pkgs.pugixml "pugixml.cpp" "pugixml" "pugixml reads 42";
  SDL2 = links "SDL2" pkgs.SDL2 "sdl.c" "sdl2" "SDL 2.32.10 starts";
  curl = check "curl" { tools = [ pkgs.pkg-config ]; libraries = [ pkgs.curl ]; } ''
    expect-true "has TLS, zlib and brotli" ((^curl.exe --version) =~ '(?s)Schannel.*zlib.*brotli')
    link curl.c libcurl
    let url = $"file:///($env.PWD | str replace --all '\' '/')/copy.ninja"
    expect "the library reads a file" (^./program.exe $url | str replace --all "\r" "" | str trim) (open --raw copy.ninja | str trim)
  '';
}
