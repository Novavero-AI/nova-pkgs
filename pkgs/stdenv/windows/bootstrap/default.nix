# nova-nix bootstrap stdenv: mkDerivation for x86_64 Windows on the seed
# ladder's native x86_64 toolchain, with the seed stdenv's shell.  It builds
# the bash that the package set's stdenv (../default.nix) runs every build
# with, and it exists for that: a stdenv whose builder is bash needs a bash
# to name first.
#
# The seed stdenv's interface, so a package builds with either:
#
#   { stdenv }:
#   stdenv.mkDerivation { name = "foo"; src = ...; }
#
# with the seed stdenv's builder and tools (../seed): busybox-w32's
# sh runs that stdenv's setup.sh, through this one's, which adds the fixup
# phase it has not (./setup.sh says how), with busybox-w32's applets as the
# coreutils, sed, grep and awk and gnumake as make.  The compilers and the
# linker are gcc-native-x86_64's and binutils-native-x86_64's, which run on
# x86_64 Windows and write x86_64-w64-mingw32, so this stdenv's system is
# x86_64-windows, and everything it builds is x86_64.  setup.sh's header
# lists what it reads, the seed stdenv's tools among them; here CC, CXX,
# LD, AR, CONFIG_SITE and buildTriple name this stdenv's, and nothing sets
# C_INCLUDE_PATH, which TinyCC alone needs.
#
# A build reaches the compilers and the linker through cc, nixpkgs'
# stdenv.cc: gcc, cc, g++, c++, ld and windres, scripts that give every
# build C at -std=gnu17, links with no time stamp and no include or library
# directory from the environment (../cc-wrapper.sh, ../link.specs and
# ../ld-wrapper.sh say how).  They have no extension: busybox takes a file
# that begins with #! for a program, and its sh and GNU make each run one
# through the sh that line names.  GNU make looks for a command with .exe
# in every directory of PATH before it looks for it with no extension in
# any, so it runs a wrapper only while PATH holds no program of the same
# name: neither toolchain's bin directory is on it.  CC, CXX and LD name
# the wrappers, as the setup hooks of nixpkgs' cc and bintools wrappers
# name theirs, and AR binutils' archiver by its path: busybox's sh runs its
# own ar applet for a command named ar, sparing make alone, which the seed
# stdenv's setup.sh names in BB_OVERRIDE_APPLETS, and the applets' ar.exe
# comes first on PATH.  GNU ar writes an archive's symbol index unless told
# not to, so it does not matter that configure finds no ranlib.  OBJDUMP
# and STRIP name binutils' programs of those names by their paths, as
# nixpkgs' bintools wrapper names them for a build, WINDRES names cc's
# windres, a wrapper of binutils' that preprocesses with
# gcc-native-x86_64's gcc (../windres-wrapper.sh says why), and a build runs
# binutils' others by their paths.
{
  lib,
  busybox-w32,
  gnumake,
  seedStdenv,
  binutils-native-x86_64,
  gcc-native-x86_64,
  unusedPrebuilt,
}:
let
  system = "x86_64-windows";
  inherit (seedStdenv) applets;
  inherit (builtins.parseDrvName gcc-native-x86_64.name) version;

  # wrap.sh writes the wrappers from their templates, with these paths.
  cc = derivation {
    name = "gcc-wrapper-${version}";
    inherit system;
    builder = "${busybox-w32}/bin/busybox.exe";
    args = [
      "sh"
      ../wrap.sh
    ];
    compilers = "${gcc-native-x86_64}/bin";
    linker = "${binutils-native-x86_64}/bin/ld.exe";
    windres = "${binutils-native-x86_64}/bin/windres.exe";
    specs = ../link.specs;
    ccWrapper = ../cc-wrapper.sh;
    ldWrapper = ../ld-wrapper.sh;
    windresWrapper = ../windres-wrapper.sh;
  };
in
{
  inherit cc;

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
        seedSetup = ../seed/setup.sh;
        initialPath = [
          applets
          gnumake
          cc
        ];
        CC = "gcc";
        CXX = "g++";
        LD = "ld";
        AR = "${binutils-native-x86_64}/bin/ar.exe";
        OBJDUMP = "${binutils-native-x86_64}/bin/objdump.exe";
        STRIP = "${binutils-native-x86_64}/bin/strip.exe";
        WINDRES = "windres";
        dllSearchPath = "${gcc-native-x86_64}/bin";
        CONFIG_SHELL = "${applets}/bin/sh.exe";
        CONFIG_SITE = ../config.site;
        # The target gcc-native-x86_64 is configured for, which
        # gcc -dumpmachine prints, since config.guess cannot work out the
        # platform from busybox's uname, whose system name is Windows_NT.
        buildTriple = "x86_64-w64-mingw32";
        # The files the seed stdenv's unpack phase removes from the
        # archive: prebuilt code no build uses (ci/unused-prebuilt.json).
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
