# GCC 4.6.4's C compiler, libgcc and MinGW-w64's runtime in one prefix, so
# that the driver links a C source into a Windows program with no flag naming
# any of them.  It builds gcc46-cxx.
#
# It is a copy of gcc-core with the runtime in its i686-w64-mingw32 directory.
# A driver that runs from another directory than the one it was configured
# with takes every prefix relative to the one it runs from, so it finds both
# here.  The runtime has to be in that directory: a cross driver reads no
# LIBRARY_PATH and searches no system directory.  The programs still name
# gcc-core's output, which stays in this one's closure.
#
# busybox's cp copies a file's data and not the nova.exec stream nova-nix
# reads the executable bit from.  None of gcc-core's files carries one, since
# neither tcc nor busybox's chmod writes it, so each copy registers as its
# original does.
{
  busybox-w32,
  gcc-core,
  mingw-w64-crt,
}:
let
  inherit (builtins.parseDrvName gcc-core.name) version;
in
derivation {
  name = "gcc-${version}";
  system = "i686-windows";
  builder = "${busybox-w32}/bin/busybox.exe";
  args = [
    "sh"
    (builtins.toFile "gcc46.sh" ''
      set -e
      cp -R "$gccCore" "$out"
      cp -R "$crt"/. "$out/$target"
    '')
  ];
  gccCore = gcc-core;
  crt = mingw-w64-crt;
  target = "i686-w64-mingw32";
}
