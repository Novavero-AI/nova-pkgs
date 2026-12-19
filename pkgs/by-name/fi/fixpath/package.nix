# fixPath: lists the DLLs a PE program or DLL imports, at load time and
# delay loaded, and rewrites their names in place, for example to absolute
# paths into the store, so that Windows loads each DLL from one place, much
# as an rpath does on ELF.  The names must have room for that: a linker
# that supports fixPath (ld-fixpath with --fixpath, or lld with /useFixPath)
# reserves space for every DLL name and lists them in a .fixPath section.
#
# `nova-nix build . -A fixpath` builds it, and bin holds fixPath.exe:
#
#   fixPath.exe list-imports prog.exe
#   fixPath.exe set-import prog.exe foo.dll C:\nix\store\...\bin\foo.dll
#
# Cargo.lock is the one of the tag, kept here so that evaluating the package
# reads no file of the download; buildRustPackage compares it with the
# source's.
{ rustPlatform, fetchzip }:
let
  version = "0.1.3";
in
rustPlatform.buildRustPackage {
  pname = "fixpath";
  inherit version;
  src = fetchzip {
    url = "https://github.com/nixcloud/fixPath/archive/refs/tags/v${version}.tar.gz";
    hash = "sha256-aDlKv9elSOTT4sZ9Q4QS3RiiyR784Unhm/0QRaLOrEY=";
  };
  cargoLock.lockFile = ./Cargo.lock;
}
