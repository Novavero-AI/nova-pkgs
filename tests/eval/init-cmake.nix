# init/cmake-look.nix, of what it answers with no build.  tests/ladder/init-cmake.sh
# runs the look itself.
let
  runTests = import ../lib/run-tests.nix;
in
runTests {
  "a look of a version that the set does not answer is refused" = {
    expr = import ../../init/cmake-look.nix { version = 2; recipe = null; };
    expected.refusal = "the package set answers version 1 of a look at a CMake project, and this nova-nix asks for version 2";
  };
}
