# nova-nix seed stdenv: mkDerivation on tools built from the seed, which
# the seed ladder's rungs build with.  The package set's bootstrap stdenv
# (../bootstrap/default.nix) is its builder and tools with the ladder's
# native x86_64 toolchain.
#
# The same interface as the package set's stdenv, so a package builds
# with either:
#
#   { stdenv }:
#   stdenv.mkDerivation { name = "foo"; src = ...; }
#
# with every tool it runs built from stage0-pe32's seed: busybox-w32's sh
# is the builder, its applets are the coreutils, sed, grep and awk, GNU
# make is gnumake, and the C compiler is tinycc-native, on msvcrt.dll.
#
# Its tools are i686 programs, and so are the programs it builds but the
# native x86_64 rungs', which its x86_64 cross compiler links.
{
  lib,
  busybox-w32,
  gnumake,
  tinycc-native,
  unusedPrebuilt,
}:
let
  system = "i686-windows";

  # tcc compiles and links, and finds its runtime and import libraries in
  # the directory -B names.
  tcc = "${tinycc-native.compiler}/bin/tcc.exe";
  cc = "${tcc} -B ${tinycc-native.libs}/lib";

  # busybox-w32's applets as commands, for programs other than busybox to
  # find on PATH: GNU make runs a recipe line with no shell syntax itself,
  # through a PATH search for its first word.  Each is a symbolic link named
  # for the applet to the copy of busybox.exe beside it, and busybox runs the
  # applet its command's name says.  Links rather than copies, which a store
  # path's NAR holds whole, or launchers TinyCC builds to start busybox.exe,
  # which Windows Defender quarantines as malware.  Every applet but make,
  # which is gnumake's; busybox --list names busybox too, whose file is
  # busybox.exe itself.
  applets = derivation {
    name = "${busybox-w32.name}-applets";
    inherit system;
    builder = "${busybox-w32}/bin/busybox.exe";
    args = [
      "sh"
      (builtins.toFile "busybox-w32-applets.sh" ''
        set -e
        mkdir -p "$out/bin"
        cp "$busybox" "$out/bin/busybox.exe"
        names=$("$busybox" --list)
        for applet in $names; do
          case $applet in
            busybox | make) ;;
            *) ln -s busybox.exe "$out/bin/$applet.exe" ;;
          esac
        done
      '')
    ];
    busybox = "${busybox-w32}/bin/busybox.exe";
  };
in
{
  inherit applets;

  # lib.makeMkDerivation makes the package: it is named pname-version when it
  # has no name, meta and passthru stay out of its derivation, and it has
  # overrideAttrs.  What follows makes the derivation from the attributes
  # that are left.
  mkDerivation = lib.makeMkDerivation (
    attrs:
    derivation (
      attrs
      // {
        inherit system;
        builder = "${busybox-w32}/bin/busybox.exe";
        args = [
          "sh"
          ./setup.sh
        ];
        initialPath = [
          applets
          gnumake
          tinycc-native.compiler
        ];
        CC = cc;
        # TinyCC is its own linker.  The iconv and gettext checks look for
        # an ld on PATH unless LD names one, and fail without; nixpkgs'
        # minimal bootstrap sets LD to tcc too.
        LD = cc;
        AR = "${tcc} -ar";
        # TinyCC's headers, then what MinGW-w64's have and TinyCC's lack.
        C_INCLUDE_PATH = "${tinycc-native.env.C_INCLUDE_PATH};${./include}";
        CONFIG_SHELL = "${applets}/bin/sh.exe";
        CONFIG_SITE = ./config.site;
        # What config.guess answers for an i686 MinGW environment, which it
        # cannot work out from busybox's uname, whose system name is
        # Windows_NT.
        buildTriple = "i686-pc-mingw32";
        # The files setup.sh's unpack phase removes from the archive:
        # prebuilt code no build uses (ci/unused-prebuilt.json).
        unusedPrebuilt = unusedPrebuilt (attrs.src or null);
      }
      # Parallel installing follows parallel building unless the package
      # says otherwise, as nixpkgs' mkDerivation sets it.
      // (
        if attrs.enableParallelBuilding or false then
          { enableParallelInstalling = attrs.enableParallelInstalling or true; }
        else
          { }
      )
    )
    // {
      # What the package fetches, which ci/sources.nix collects: its src,
      # unless that is a path in the tree.
      srcs = if (attrs.src or null) ? outputHash then [ attrs.src ] else [ ];
    }
  );
}
