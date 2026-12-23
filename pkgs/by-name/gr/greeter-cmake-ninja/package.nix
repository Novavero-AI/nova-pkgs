# greeter-cmake and the libgreet-cmake it links, each built by ninja from
# the build.ninja files cmake writes for it.  The program is the same as greeter-cmake's.
#
#   nova-nix build . -A greeter-cmake-ninja
#   .\result\bin\greeter-cmake.exe
{ greeter-cmake, libgreet-cmake }:
greeter-cmake.override {
  useNinja = true;
  libgreet-cmake = libgreet-cmake.override { useNinja = true; };
}
