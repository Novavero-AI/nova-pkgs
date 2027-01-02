# windows.services.<name>: services the Service Control Manager runs. A service's
# own module sets these, as NixOS' set systemd.services.
{ lib, config, ... }:
let
  inherit (lib) mkOption types;
  names = description: mkOption { type = types.listOf types.str; default = [ ]; inherit description; };
  service = { name, ... }: {
    options = {
      enable = mkOption { type = types.bool; default = true; description = "Whether the service is registered."; };
      description = mkOption { type = types.str; default = name; };
      argv = mkOption { type = types.nonEmptyListOf types.str; description = "The full path of an .exe, and its arguments, unquoted."; };
      environment = mkOption { type = types.attrsOf types.str; default = { }; };
      type = mkOption {
        type = types.enum [ "simple" "oneshot" "native" ];
        default = "simple";
        description = "simple: a console program. oneshot: one that does its work and ends. native: one that speaks the Service Control Manager's protocol itself.";
      };
      account = mkOption {
        type = types.enum [ "virtual" "localService" "networkService" "system" ];
        default = "virtual";
        description = "virtual: an account of the service's own, NT SERVICE\\nix-<name>.";
      };
      requires = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Services that start first, ours by name and Windows' own as windows:NAME.";
      };
      bindsTo = names "Like requires, and the service stops when one of these does.";
      wants = names "Services that start along with it, which it does not need.";
      after = names "Services that start before it where they are enabled.";
      ready = mkOption {
        type = types.nullOr (types.attrTag {
          tcp = mkOption { type = types.port; description = "It listens on this port."; };
          pipe = mkOption { type = types.str; description = "This named pipe is there."; };
          exec = mkOption { type = types.nonEmptyListOf types.str; description = "This program ends with exit code 0."; };
        });
        default = null;
        description = "What shows that a simple service is ready, which those that require it wait for.";
      };
      remainAfterExit = mkOption { type = types.bool; default = false; description = "Whether a oneshot counts as running once its work is done."; };
      restart = mkOption { type = types.enum [ "no" "on-failure" "always" ]; default = "on-failure"; };
      restartSec = mkOption { type = types.ints.between 0 3600; default = 5; };
      startAt = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "Mon..Fri 09:00";
        description = "When a timer starts it, in local time, as systemd.time(7) writes calendar events.";
      };
      timer = {
        persistent = mkOption { type = types.bool; default = true; description = "Whether a time that passed while the PC was off is made up for."; };
        randomizedDelaySec = mkOption { type = types.ints.unsigned; default = 0; };
      };
      listens = mkOption {
        type = types.listOf types.port;
        default = [ ];
        description = "TCP ports it takes for itself. A switch is refused where a program other than a service of systemw's has one.";
      };
      timeoutStartSec = mkOption { type = types.ints.between 1 86400; default = 90; };
      timeoutStopSec = mkOption { type = types.ints.between 1 600; default = 30; };
    };
  };
in
{
  options.windows.services = mkOption { type = types.attrsOf (types.submodule service); default = { }; };
  options.systemw.package = mkOption { type = types.package; description = "The systemw that runs the services."; };
  options.system.manifest = mkOption { type = types.attrsOf types.anything; internal = true; };

  config.system.manifest.format = 2;
  config.system.manifest.package = "${config.systemw.package}";
  config.system.manifest.sections.services = lib.mapAttrs (
    name: s:
    let
      unit = { inherit name; } // builtins.removeAttrs s [ "enable" "_module" ];
    in
    {
      inherit unit;
      # The text without its context: a hash is of what it says.
      hash = builtins.hashString "sha256" (builtins.unsafeDiscardStringContext (builtins.toJSON unit));
    }
  ) (lib.filterAttrs (_: s: s.enable) config.windows.services);
}
