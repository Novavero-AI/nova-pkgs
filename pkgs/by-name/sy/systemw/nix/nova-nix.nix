# nova.nix: the release of nova-nix this PC runs. `novaos-rebuild switch` brings its
# daemon to it: the release installs itself, and also sees to the build accounts.
{ config, lib, pkgs, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.nova.nix;
in
{
  options.nova.nix = {
    version = mkOption {
      type = types.nullOr (types.strMatching "[0-9]+(\\.[0-9]+)+");
      default = null;
      example = "0.26.0.0";
      description = "null leaves nova-nix as it is. An older release than the PC has is refused, and so is an update to one before 0.26, which cannot install itself.";
    };
    sha256 = mkOption { type = types.strMatching "[0-9a-f]{64}"; description = "The release's hash of nova-nix-windows-x64.zip, from its SHA256SUMS."; };
  };
  config.system.manifest.sections = lib.mkIf (cfg.version != null) {
    novaNix = {
      inherit (cfg) version;
      archive = {
        path = "${pkgs.fetchurl { url = "https://github.com/Novavero-AI/nova-nix/releases/download/v${cfg.version}/nova-nix-windows-x64.zip"; inherit (cfg) sha256; }}";
        inherit (cfg) sha256;
      };
    };
  };
}
