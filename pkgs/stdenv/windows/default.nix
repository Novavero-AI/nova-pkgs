# nova-nix stdenv: mkDerivation for x86_64 Windows on the seed ladder's
# native x86_64 toolchain, the package set's stdenv, built as nixpkgs' generic
# stdenv is: bash runs every package's build, which sources the file a stdenv
# derivation holds, its $out/setup, and runs the phases that file defines.
#
#   { stdenv }:
#   stdenv.mkDerivation { name = "foo"; src = ...; }
#
# makes, as nixpkgs' mkDerivation does, a derivation whose builder is bash,
# whose arguments are -e, source-stdenv.sh and the package's own builder
# script, or default-builder.sh, which runs genericBuild (a package's own
# args replace them), and whose stdenv attribute is the derivation below.
# source-stdenv.sh sources $stdenv/setup first.  $out/setup is nixpkgs'
# generic stdenv's setup.sh, fetched at one revision and unchanged, behind
# the commands of the preHook (pre-hook.sh), with the setup hooks in
# setup-hooks sourced as the stdenv's default native build inputs, which is
# where nixpkgs sources a cc wrapper's.  stdenv-builder.sh writes the file.
# What Windows needs of setup.sh, which it has no hook for, each of these
# does, and its header says why:
#
#   pre-hook.sh                  spells the paths the builder hands over with
#                                forward slashes, as everything that reads
#                                them takes them, and sets the outputs
#                                setup.sh writes a package's setup hook and
#                                propagated inputs to
#   setup-hooks/unpack.sh        unpacks a source directory and an archive
#                                with busybox's cp and tar, and removes the
#                                prebuilt files no build uses
#   setup-hooks/configure.sh     runs configure through the stdenv's bash,
#                                and names the platform it builds on
#   setup-hooks/dependency-flags.sh
#                                gives the compiler and the linker each
#                                dependency's include and lib directories
#   setup-hooks/dll-paths.sh     writes the store path of each DLL an output
#                                imports into the file that imports it
#   setup-hooks/bundle-dlls.sh   copies beside a program linked without the
#                                slots dll-paths.sh writes, such as a
#                                prebuilt one, each DLL it imports
#   setup-hooks/license-files.sh copies the license files of the source into
#                                each output
#
# Two of nixpkgs' default hooks are not here, since a command each needs is
# not in busybox-w32's applets: multiple-outputs.sh, whose moveToOutput runs
# readlink -m, which busybox's readlink does not take, and patch-shebangs.sh,
# whose patchShebangs runs stat --printf, which busybox's stat does not
# take.  So a package has one output, out, and patchShebangs is not defined.
# __structuredAttrs is refused: pre-hook.sh respells the environment's
# variables, and a structured attribute is not in the environment.
#
# Two stdenvs stand before this one in the set, since bash is a package: the
# seed stdenv builds the tools and the toolchain (../seed), and the
# bootstrap stdenv, busybox-w32's sh running a script, builds bash with them
# (./bootstrap).  Everything this stdenv builds is built by bash, as the
# bootstrap stdenv's own packages are built by busybox's sh.
#
# The tools are busybox-w32's applets as the coreutils, sed, grep, awk and
# tar, as the bootstrap stdenv's are, gnumake-native as make, and bash in
# place of the applet of that name, busybox-w32's own ash, all in one
# directory, where each reads file names and arguments as UTF-8 (tools.sh
# says how).  gnumake-native is GNU make compiled by the bootstrap
# stdenv's GCC, and gnumake, the make of the seed and bootstrap stdenvs,
# compiled by TinyCC, is not: it runs a recipe that needs a shell from a
# batch file whose lines end in CR LF, and bash reads the CR as part of each
# line's last word (gnumake-native's package.nix says more).  So that bash
# and gnumake-native do not depend on this stdenv, the bootstrap stdenv
# builds both.  The compilers and the linker are gcc-native-x86_64's and
# binutils-native-x86_64's, which run on x86_64 Windows and write
# x86_64-w64-mingw32, so this stdenv's system is x86_64-windows, and
# everything it builds is x86_64.  A build reaches them through cc,
# nixpkgs' stdenv.cc: gcc, cc, g++, c++, ld and windres, programs that run
# the toolchain's with the flags every build gets (wrap-cc.sh says which), as
# the bootstrap stdenv's scripts do, and binutils' others under their own
# names, ar and ranlib among them, as nixpkgs' bintools wrapper has them.
# They are programs and not scripts so that anything can start them, cmake and
# ninja as well as bash and make: Windows starts an .exe, and reads no #!
# line.  Neither toolchain's bin directory is on PATH, where a program of the
# same name could be found before a wrapper.  cc comes before the tools on
# PATH, so ar and strings are binutils' and not busybox's applets, whose ar
# writes no symbol index.  CC, CXX, LD and WINDRES name cc's programs, as the
# setup hooks of nixpkgs' cc and bintools wrappers name theirs, and AR,
# OBJDUMP, RANLIB and STRIP name binutils' by their paths, which cmake takes
# as they are.
{
  lib,
  bash,
  fetchurl,
  gnumake-native,
  makeBinaryWrapper,
  seedStdenv,
  binutils-native-x86_64,
  gcc-native-x86_64,
  dllpath,
  unusedPrebuilt,
}:
let
  system = "x86_64-windows";
  inherit (seedStdenv) applets;
  inherit (builtins.parseDrvName gcc-native-x86_64.name) version;

  # The tools a build starts with, bash, the applets and make, which read file
  # names and arguments as UTF-8 (tools.sh says how).
  tools = derivation {
    name = "stdenv-windows-tools";
    inherit system;
    builder = "${bash}/bin/bash.exe";
    args = [
      "-e"
      ./tools.sh
    ];
    inherit applets bash;
    make = gnumake-native;
    manifest = ./utf-8.manifest;
  };

  # The bash that runs every build.  .exe, since a program that Windows
  # starts needs a name it can open.
  shell = "${tools}/bin/bash.exe";

  # nixpkgs' generic stdenv's setup.sh, the commit it is fetched at and the
  # file's hash.
  nixpkgsRev = "5eb598da22ce76bc18ec85ecc1de66ca838b3514";
  setupScript = fetchurl {
    url = "https://raw.githubusercontent.com/NixOS/nixpkgs/${nixpkgsRev}/pkgs/stdenv/generic/setup.sh";
    sha256 = "6d4bedeeb9a40cca94eed15bea2ce3ab77f65908470c62b62399ba9b04ac02ab";
  };

  # The compilers, the linker and the resource compiler with the flags every
  # build gets, each a program that makeBinaryWrapper makes (wrap-cc.sh says
  # how).
  cc = derivation {
    name = "gcc-binary-wrapper-${version}";
    inherit system;
    builder = shell;
    args = [
      "-e"
      ./wrap-cc.sh
    ];
    inherit applets makeBinaryWrapper;
    compilers = "${gcc-native-x86_64}/bin";
    linker = "${binutils-native-x86_64}/bin/ld.exe";
    windres = "${binutils-native-x86_64}/bin/windres.exe";
    binutils = "${binutils-native-x86_64}/bin";
    specs = ./link.specs;
    dllpathSpecs = ./dllpath.specs;
  };

  # The stdenv itself, as nixpkgs' generic stdenv is a derivation: the file a
  # build sources, which stdenv-builder.sh writes from these.
  stdenv = derivation {
    name = "stdenv-windows";
    inherit system;
    builder = shell;
    args = [
      "-e"
      ./stdenv-builder.sh
    ];
    inherit shell;
    initialPath = [ tools ];
    defaultNativeBuildInputs = [
      ./setup-hooks/dependency-flags.sh
      ./setup-hooks/unpack.sh
      ./setup-hooks/configure.sh
      ./setup-hooks/dll-paths.sh
      ./setup-hooks/bundle-dlls.sh
      ./setup-hooks/license-files.sh
      cc
    ];
    preHook = builtins.readFile ./pre-hook.sh;
    setup = setupScript;
  };
in
stdenv
// {
  inherit cc tools;

  # lib.makeMkDerivation makes the package: it is named pname-version when it
  # has no name, meta and passthru stay out of its derivation, and it has
  # overrideAttrs.  What follows makes the derivation from the attributes
  # that are left, as nixpkgs' mkDerivation does: bash runs the package's
  # builder script, or genericBuild, after sourcing the stdenv's setup.
  mkDerivation = lib.makeMkDerivation (
    attrs:
    if attrs.__structuredAttrs or false then
      throw "stdenv.mkDerivation: ${attrs.name} sets __structuredAttrs, which this stdenv does not support: its pre-hook respells the environment's variables, and a structured attribute is not one"
    else
      derivation (
        attrs
        // {
          inherit system stdenv;
          builder = shell;
          args =
            attrs.args or [
              "-e"
              ./source-stdenv.sh
              (attrs.builder or ./default-builder.sh)
            ];
          CC = "gcc";
          CXX = "g++";
          LD = "ld";
          AR = "${binutils-native-x86_64}/bin/ar.exe";
          OBJDUMP = "${binutils-native-x86_64}/bin/objdump.exe";
          RANLIB = "${binutils-native-x86_64}/bin/ranlib.exe";
          STRIP = "${binutils-native-x86_64}/bin/strip.exe";
          WINDRES = "windres";
          dllSearchPath = "${gcc-native-x86_64}/bin";
          DLLPATH = "${dllpath}/bin/dllpath.exe";
          CONFIG_SITE = ./config.site;
          # The target gcc-native-x86_64 is configured for, which
          # gcc -dumpmachine prints, since config.guess cannot work out the
          # platform from busybox's uname, whose system name is Windows_NT.
          buildTriple = "x86_64-w64-mingw32";
          # The files the unpack removes from the archive: prebuilt code no
          # build uses (ci/unused-prebuilt.json).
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

  # What the stdenv fetches, with a package's: setup.sh.
  srcs = [ setupScript ];
}
