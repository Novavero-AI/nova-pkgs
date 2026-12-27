# pkg-config, as CI builds and runs it (pkg-config.sh).  Each check forbids
# substitutes, as the checks kaem builds do (see check.nix), so the stdenv
# builds it on every run.
#
# cases asks pkg-config about .pc files made for it, with no package and no
# cmake, for its answers and how the environment has it find them.
#
# packages asks it about each package of the set that installs a .pc file, as
# a build that takes the package as an input finds it, and links with its
# answers.
#
# names is the text of pkgs/library-names.json, from the .pc files, the
# libraries, the programs and the CMake package files that the packages install.
#
# zlib-pc asks it about zlib alone, which needs no more than the stdenv and
# pkg-config to build.
#
# zlib-gcc is zlib's program linked by gcc alone, so a job without cmake runs
# it too.
#
# zlib, libpng, brotli, curl, sdl2 and openssl are each a program that cmake
# builds with FindPkgConfig's pkg_check_modules, in Makefiles, and with ninja
# under the name's -ninja.  libpng's takes libpng alone, whose zlib comes to it
# as a propagated input.
#
# static links libcurl.a in place of libcurl.dll with the flags
# --static gives.
#
# static-libraries links the static libraries of ten packages that have DLLs too,
# by the names that a project that links statically looks for.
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
    openssl = {
      modules = [ "openssl" ];
      buildInputs = [ pkgs.openssl ];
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
    [ "SDL2_mixer" pkgs.SDL2_mixer.version pkgs.SDL2_mixer ]
    [ "SDL2_net" pkgs.SDL2_net.version pkgs.SDL2_net ]
    [ "sdl3" pkgs.sdl3.version pkgs.sdl3 ]
    [ "sdl3-image" pkgs.sdl3-image.version pkgs.sdl3-image ]
    [ "sdl3-mixer" pkgs.sdl3-mixer.version pkgs.sdl3-mixer ]
    [ "sdl3-ttf" pkgs.sdl3-ttf.version pkgs.sdl3-ttf ]
    [ "openssl" pkgs.openssl.version pkgs.openssl ]
    [ "libssl" pkgs.openssl.version pkgs.openssl ]
    [ "libcrypto" pkgs.openssl.version pkgs.openssl ]
    [ "libffi" pkgs.libffi.version pkgs.libffi ]
    [ "python3" "3.14" pkgs.python3 ]
    [ "python3-embed" "3.14" pkgs.python3 ]
    [ "liblz4" pkgs.lz4.version pkgs.lz4 ]
    [ "libcjson" pkgs.cjson.version pkgs.cjson ]
    [ "sqlite3" pkgs.sqlite.version pkgs.sqlite ]
    [ "libdeflate" pkgs.libdeflate.version pkgs.libdeflate ]
    [ "bzip2" pkgs.bzip2.version pkgs.bzip2 ]
    [ "liblzma" pkgs.xz.version pkgs.xz ]
    [ "libzstd" pkgs.zstd.version pkgs.zstd ]
    [ "freetype2" "26.7.20" pkgs.freetype ]
    [ "pugixml" pkgs.pugixml.version pkgs.pugixml ]
    [ "glfw3" pkgs.glfw.version pkgs.glfw ]
    [ "raylib" "${pkgs.raylib.version}.0" pkgs.raylib ]
    [ "catch2" pkgs.catch2_3.version pkgs.catch2_3 ]
    [ "catch2-with-main" pkgs.catch2_3.version pkgs.catch2_3 ]
    [ "nlohmann_json" pkgs.nlohmann_json.version pkgs.nlohmann_json ]
    [ "SPIRV-Headers" "1.202610.0" pkgs.spirv-headers ]
    [ "SPIRV-Tools" "2026.5.1" pkgs.spirv-tools ]
    [ "SPIRV-Tools-shared" "2026.5.1" pkgs.spirv-tools ]
    [ "shaderc" "${pkgs.shaderc.version}.1" pkgs.shaderc ]
    [ "shaderc_combined" "${pkgs.shaderc.version}.1" pkgs.shaderc ]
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

  names = check "names" {
    installed = builtins.concatStringsSep "\n" (
      map (name: "${name} ${pkgs.${name}}") (import ../../ci/package-names.nix)
    );
    modules = builtins.attrNames (import ../../pkgs/find-module-names.nix);
    buildPhase = "source ./names.sh > names.json";
    installPhase = "cp names.json \"$out\"";
  };

  zlib-pc = answersOf "zlib-pc" [ zlibModule ];

  # The fixup copies zlib1.dll beside a program linked with no slot for its
  # path, which then runs all the same, so the build checks that the program
  # holds the path.
  zlib-gcc = check "zlib-gcc" {
    buildInputs = [ pkgs.zlib ];
    buildPhase = "gcc -o zlib.exe cmake/zlib.c $(pkg-config --cflags --libs zlib)";
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp zlib.exe "$prefix/bin"
    '';
    postFixup = ''"$DLLPATH" --list "$prefix/bin/zlib.exe" | grep -- '-zlib.bin.zlib1\.dll' '';
  };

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

  static-libraries = check "static-libraries" {
    buildInputs = [
      pkgs.brotli
      pkgs.bzip2
      pkgs.cjson
      pkgs.libdeflate
      pkgs.libpng
      pkgs.lz4
      pkgs.sqlite
      pkgs.xz
      pkgs.zlib
      pkgs.zstd
    ];
    buildPhase = ''
      gcc $CPPFLAGS -o static-libraries.exe static-libraries.c $LDFLAGS \
        -l:lib{brotlidec,brotlienc,brotlicommon,bz2,cjson,deflate,png16,lz4,sqlite3,lzma,z,zstd}.a
    '';
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp static-libraries.exe "$prefix/bin"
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
