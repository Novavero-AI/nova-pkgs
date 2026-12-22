# pkg-config, as the Stdenv (Windows) CI jobs build and run it
# (pkg-config.sh).  Each check forbids substitutes, as the checks kaem builds
# do (see check.nix), so the stdenv builds it on every run.
#
# cases asks pkg-config about .pc files made for it, with no package and no
# cmake, for its answers and how the environment has it find them.
#
# packages asks it about each package of the set that installs a .pc file, as
# a build that takes the package as an input finds it, and links with its
# answers.
#
# zlib and brotli are each a program that cmake builds with
# FindPkgConfig's pkg_check_modules, in Makefiles, and with ninja under the
# name's -ninja.
let
  pkgs = import ../.. { };
  inherit (pkgs) stdenv;

  check =
    name: attrs:
    stdenv.mkDerivation (
      {
        name = "pkg-config-${name}";
        src = ./pkg-config;
        dontConfigure = true;
        allowSubstitutes = false;
      }
      // attrs
      // {
        nativeBuildInputs = [ pkgs.pkg-config ] ++ attrs.nativeBuildInputs or [ ];
      }
    );

  program =
    name:
    {
      modules,
      buildInputs,
      ninja ? false,
    }:
    check "${name}${if ninja then "-ninja" else ""}" {
      nativeBuildInputs = [ pkgs.cmake ] ++ (if ninja then [ pkgs.ninja ] else [ ]);
      inherit buildInputs;
      dontConfigure = false;
      cmakeDir = "../cmake";
      cmakeFlags = [
        "-DPROGRAM=${name}"
        "-DMODULES=${builtins.concatStringsSep ";" modules}"
      ];
    };

  libraries = {
    zlib = {
      modules = [ "zlib" ];
      buildInputs = [ pkgs.zlib ];
    };
    brotli = {
      modules = [
        "libbrotlienc"
        "libbrotlidec"
      ];
      buildInputs = [ pkgs.brotli ];
    };
  };

  modules = [
    [ "zlib" "1.3.2" pkgs.zlib ]
    [ "libbrotlicommon" pkgs.brotli.version pkgs.brotli ]
    [ "libbrotlidec" pkgs.brotli.version pkgs.brotli ]
    [ "libbrotlienc" pkgs.brotli.version pkgs.brotli ]
    [ "liblz4" pkgs.lz4.version pkgs.lz4 ]
    [ "libcjson" pkgs.cjson.version pkgs.cjson ]
    [ "libdeflate" pkgs.libdeflate.version pkgs.libdeflate ]
    [ "pugixml" pkgs.pugixml.version pkgs.pugixml ]
  ];
in
{
  cases = check "cases" {
    buildPhase = "bash ./cases.sh \"$PWD/pc\" | tee answers";
    installPhase = "cp answers \"$out\"";
  };

  packages = check "packages" {
    buildInputs = map (module: builtins.elemAt module 2) modules;
    expected = builtins.concatStringsSep "\n" (
      map (module: builtins.concatStringsSep " " (map (part: "${part}") module)) modules
    );
    buildPhase = "source ./packages.sh | tee answers";
    installPhase = "cp answers \"$out\"";
  };
}
// builtins.mapAttrs program libraries
// builtins.listToAttrs (
  map (name: {
    name = "${name}-ninja";
    value = program name (libraries.${name} // { ninja = true; });
  }) (builtins.attrNames libraries)
)
