# greeter-cmake and the libgreet-cmake it links, each built by ninja from
# the build.ninja files cmake's setup hook writes when ninja's setup hook
# builds the package.  The program is the same as greeter-cmake's.
#
#   nova-nix build . -A tests.greeter-cmake-ninja
#   .\result\bin\greeter-cmake.exe
{ greeter-cmake, libgreet-cmake }:
greeter-cmake.override {
  useNinja = true;
  libgreet-cmake = libgreet-cmake.override { useNinja = true; };
}
