# Nushell, a shell whose pipelines carry structured data, built by
# buildRustPackage with its default features.
#
# minimal builds it with none of them: no HTTP client, SQLite, plugins,
# trash, or language, debug and MCP servers.  ../nushell-minimal is that.
#
# The source is fetched by fetchzip, which nova-nix unpacks itself: the
# release's archive holds symbolic links, which busybox's tar cannot make
# on Windows, so the stdenv's unpack could not read the archive.
{
  rustPlatform,
  fetchzip,
  minimal ? false,
}:
rustPlatform.buildRustPackage {
  pname = if minimal then "nushell-minimal" else "nushell";
  version = "0.118.0";
  src = fetchzip {
    url = "https://github.com/nushell/nushell/archive/refs/tags/0.118.0.tar.gz";
    hash = "sha256-DdOtEMsPtjeKjaywPPIncMerh2obOda1AKGTJFK92Kc=";
  };
  cargoHash = "sha256-kiW8xaIobhwzrEp+kxlNEQhBZHr9j5gz/WiURn4rrjs=";
  buildNoDefaultFeatures = minimal;
  # pdh.dll, the Performance Data Helper, which sysinfo reads the load of
  # the processors with.
  systemDlls = [ "pdh.dll" ];
}
