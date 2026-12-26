# The libraries in names, as projects find them with find_package
# (find-package.sh).  Others of the set install a CMake package too, SDL2 and
# curl among them, and have no program here.  Each check forbids substitutes,
# as the checks kaem builds do (see check.nix), so the stdenv builds it on
# every run.
#
# Each is a program that takes the one library alone, which cmake builds in
# Makefiles, and with ninja under the name's -ninja.  None shows a window,
# since the machine that runs them may have no display.
let
  pkgs = import ../.. { };

  program =
    name: ninja:
    pkgs.stdenv.mkDerivation {
      name = "find-package-${name}${if ninja then "-ninja" else ""}";
      src = ./find-package;
      allowSubstitutes = false;
      nativeBuildInputs = [ pkgs.cmake ] ++ (if ninja then [ pkgs.ninja ] else [ ]);
      buildInputs = [ pkgs.${name} ];
      cmakeFlags = [ "-DPROGRAM=${name}" ];
    };

  names = [
    "catch2_3"
    "glfw"
    "glm"
    "nlohmann_json"
    "openssl"
    "raylib"
    "sdl3"
  ];
in
builtins.listToAttrs (
  builtins.concatMap (name: [
    {
      inherit name;
      value = program name false;
    }
    {
      name = "${name}-ninja";
      value = program name true;
    }
  ]) names
)
