# services.openssh: the sshd that comes with Windows, as a service of systemw's
# own beside the one Windows has, `sshd`, which stays as it is. Give the two
# different ports.
{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.services.openssh;
  value = v: if v == true then "yes" else if v == false then "no" else toString v;
  text = lib.concatStrings (
    map (p: "Port ${toString p}\n") cfg.ports
    ++ map (a: "ListenAddress ${a}\n") cfg.listenAddresses
    ++ map (k: "HostKey ${k}\n") cfg.hostKeys
    ++ lib.mapAttrsToList (name: v: "${name} ${value v}\n") cfg.settings
  ) + cfg.extraConfig;
in
{
  options.services.openssh = {
    enable = lib.mkEnableOption "an SSH server";
    program = mkOption { type = types.str; default = "C:/Windows/System32/OpenSSH/sshd.exe"; };
    ports = mkOption { type = types.nonEmptyListOf types.port; default = [ 22 ]; };
    listenAddresses = mkOption { type = types.listOf types.str; default = [ ]; description = "Every address where there is none."; };
    hostKeys = mkOption {
      type = types.nonEmptyListOf types.str;
      default = [ "__PROGRAMDATA__/ssh/ssh_host_ed25519_key" "__PROGRAMDATA__/ssh/ssh_host_ecdsa_key" ];
      description = "The keys this PC shows clients. sshd makes the default ones where they are missing; others have to be there.";
    };
    settings = mkOption { type = types.attrsOf (types.oneOf [ types.bool types.int types.str ]); default = { }; };
    extraConfig = mkOption {
      type = types.lines;
      default = ''
        Match Group administrators
          AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys
      '';
      description = "The end of sshd_config, where Match blocks go.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.openssh.settings = {
      AuthorizedKeysFile = lib.mkDefault ".ssh/authorized_keys";
      Subsystem = lib.mkDefault "sftp sftp-server.exe";
      # The default is the file of Windows' own sshd.
      PidFile = lib.mkDefault "none";
    };
    windows.services.openssh = {
      description = "OpenSSH server";
      type = "native";
      # It starts a session as the user who signs in.
      account = "system";
      # On an address of its own it can share a port, and sshd says where not.
      listens = lib.mkIf (cfg.listenAddresses == [ ]) cfg.ports;
      argv = [ cfg.program "-f" "${builtins.toFile "sshd_config" text}" ];
    };
  };
}
