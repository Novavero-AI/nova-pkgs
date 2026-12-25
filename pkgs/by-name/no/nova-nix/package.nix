# nova-nix as its release for Windows has it, not built from source here: that needs
# GHC, which is not in the set.
#
#   nova-nix profile add . -A nova-nix
#
# The installer puts the profile's bin ahead of its own in Path, so the nova-nix of
# the profile is the one that runs, and `nova-nix profile rollback` gives back the
# one before.  The service of an install for every user runs the nova-nix that was
# installed, whatever a profile holds.
{ stdenv, fetchzip }:
stdenv.mkDerivation rec {
  pname = "nova-nix";
  version = "0.21.0.0";

  src = fetchzip {
    url = "https://github.com/Novavero-AI/nova-nix/releases/download/v${version}/nova-nix-windows-x64.zip";
    hash = "sha256-KB+IyCIW1h2b4faI55g5hc9OpEtqIKHjhcrFXQNzIMA=";
  };

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$prefix/share/licenses/nova-nix"
    cp -r bin share "$prefix"
    cp LICENSE NOTICE THIRD-PARTY-NOTICES.txt "$prefix/share/licenses/nova-nix"
    runHook postInstall
  '';

  # The programs stay the release's, byte for byte.
  dontFixup = true;

  # <nix/fetchurl.nix> is a file of nova-nix's own, found from where the program is.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$prefix/bin/nova-nix" --version | grep -F '${version}'
    "$prefix/bin/nova-nix" eval --expr 'builtins.isFunction (import <nix/fetchurl.nix>)' | grep true
    runHook postInstallCheck
  '';

  meta = {
    description = "Nix for Windows, Linux and macOS, written in Haskell";
    group = "Programs";
    homepage = "https://github.com/Novavero-AI/nova-nix";
    mainProgram = "nova-nix";
  };
}
