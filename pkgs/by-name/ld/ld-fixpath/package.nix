# GNU ld with --fixpath and --fixpath-dll-dir: binutils-native-x86_64's
# linker, built from the same archive by the same recipe, with
# ./fixpath.patch applied.
#
#   --fixpath              pad each DLL name in the import tables, at load
#                          time and delay loaded, to --fixpath-size bytes
#                          (301 unless given), and list the names in a
#                          .fixPath section, so that fixpath can rewrite a
#                          name in place later
#   --fixpath-dll-dir=DIR  import a DLL found in DIR by its absolute path
#                          (implies --fixpath, may be repeated); a DLL in
#                          no such directory keeps its name
#
# The stdenv links with it: gcc's linker spec names its ld.exe, every link
# gets --fixpath, and --fixpath-dll-dir for each dependency's bin directory
# (pkgs/stdenv/windows/wrap-bash.sh and setup-hooks/fixpath-dll-dirs.sh).
# Without either flag the linker writes what binutils-native-x86_64's does.
#
# Only ld and what it links are built and installed (all-ld, install-ld):
# bin/ld.exe and bin/ld.bfd.exe, the same again in x86_64-w64-mingw32/bin,
# the linker scripts in x86_64-w64-mingw32/lib/ldscripts, and bfd's and
# libctf's headers and static libraries, which install-ld installs first.
{ binutils-native-x86_64 }:
binutils-native-x86_64.overrideAttrs (old: {
  name = "ld-fixpath-${(builtins.parseDrvName old.name).version}";

  patches = [ ./fixpath.patch ];

  buildPhase = ''
    make -j$NIX_BUILD_CORES $makeFlags all-ld
  '';

  installPhase = ''
    make $makeFlags install-ld prefix="$prefix"
  '';
})
// {
  # binutils-x86_64 lists the archive it builds; overrideAttrs makes the
  # derivation again, which names src in srcs.
  srcs = [ ];
}
