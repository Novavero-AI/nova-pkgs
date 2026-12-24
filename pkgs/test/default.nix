# The set's test programs: small packages built with its stdenv as a
# project's own are, which CI builds and runs.  nixpkgs keeps its own here
# too, under the attribute tests.
#
#   nova-nix build . -A tests.greeter
#
# callPackage is the set's, so a test takes stdenv, cmake or zlib with every
# overlay in it.  The tests are no attributes of the set itself, so what one
# takes from another is passed here.
{ callPackage }:
rec {
  greeter = callPackage ./greeter/package.nix { inherit libgreet; };
  greeter-cmake = callPackage ./greeter-cmake/package.nix { inherit libgreet-cmake; };
  greeter-cmake-ninja = callPackage ./greeter-cmake-ninja/package.nix {
    inherit greeter-cmake libgreet-cmake;
  };
  libgreet = callPackage ./libgreet/package.nix { };
  libgreet-cmake = callPackage ./libgreet-cmake/package.nix { };
  zdemo = callPackage ./zdemo/package.nix { };
}
