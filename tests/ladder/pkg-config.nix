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
# zlib-pc asks it about zlib alone, which needs no more than the stdenv and
# pkg-config to build.
#
# zlib, libpng, brotli, curl and sdl2 are each a program that cmake builds with
# FindPkgConfig's pkg_check_modules, in Makefiles, and with ninja under the
# name's -ninja.  libpng's takes libpng alone, whose zlib comes to it as a
# propagated input.
#
# static links libcurl.a in place of libcurl.dll with the flags
# --static gives.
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
    libpng = {
      modules = [ "libpng" ];
      buildInputs = [ pkgs.libpng ];
    };
    brotli = {
      modules = [
        "libbrotlienc"
        "libbrotlidec"
      ];
      buildInputs = [ pkgs.brotli ];
    };
    curl = {
      modules = [ "libcurl" ];
      buildInputs = [ pkgs.curl ];
    };
    sdl2 = {
      modules = [ "sdl2" ];
      buildInputs = [ pkgs.SDL2 ];
    };
  };

  zlibModule = [ "zlib" "1.3.2" pkgs.zlib ];

  modules = [
    zlibModule
    [ "libpng" pkgs.libpng.version pkgs.libpng ]
    [ "libbrotlicommon" pkgs.brotli.version pkgs.brotli ]
    [ "libbrotlidec" pkgs.brotli.version pkgs.brotli ]
    [ "libbrotlienc" pkgs.brotli.version pkgs.brotli ]
    [ "libcurl" pkgs.curl.version pkgs.curl ]
    [ "sdl2" pkgs.SDL2.version pkgs.SDL2 ]
    [ "liblz4" pkgs.lz4.version pkgs.lz4 ]
    [ "libcjson" pkgs.cjson.version pkgs.cjson ]
    [ "libdeflate" pkgs.libdeflate.version pkgs.libdeflate ]
    [ "pugixml" pkgs.pugixml.version pkgs.pugixml ]
  ];

  # Each of modules is a name, a version and the package that installs the file.
  answersOf =
    name: modules:
    check name {
      buildInputs = map (module: builtins.elemAt module 2) modules;
      expected = builtins.concatStringsSep "\n" (
        map (module: builtins.concatStringsSep " " (map (part: "${part}") module)) modules
      );
      buildPhase = "source ./packages.sh | tee answers";
      installPhase = "cp answers \"$out\"";
    };
in
{
  cases = check "cases" {
    buildPhase = "bash ./cases.sh \"$PWD/pc\" | tee answers";
    installPhase = "cp answers \"$out\"";
  };

  packages = answersOf "packages" modules;
  zlib-pc = answersOf "zlib-pc" [ zlibModule ];

  static = check "static" {
    buildInputs = [ pkgs.curl ];
    buildPhase = ''
      gcc -o curl-static.exe cmake/curl.c $(pkg-config --static --cflags --libs libcurl | sed 's/-lcurl /-l:libcurl.a /')
    '';
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp curl-static.exe "$prefix/bin"
    '';
  };
}
// builtins.mapAttrs program libraries
// builtins.listToAttrs (
  map (name: {
    name = "${name}-ninja";
    value = program name (libraries.${name} // { ninja = true; });
  }) (builtins.attrNames libraries)
)
