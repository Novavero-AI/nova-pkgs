# systemw: the services of a whole Windows PC, declared in one file with the
# options of NixOS and run by Windows' Service Control Manager.
#
#   pkgs.systemw.system { services.openssh.enable = true; }
#
# is a generation, which `novaos-rebuild switch` brings the PC to.  The programs are
# in a repository of their own, https://github.com/Novavero-AI/systemW, whose
# README.md says how all this is used.  The options are here, since they use this
# tree's lib and packages.  What the two agree on is the manifest that
# nix/services.nix writes, and its format.
#
# Cargo.lock is the source's own, here because evaluation reads it, before the
# source is fetched.  A checkout of systemW builds itself with this package, by
# overriding src and lockFile.
{
  pkgs,
  rustPlatform,
  stdenv,
  fetchzip,
  src ? fetchzip {
    url = "https://github.com/Novavero-AI/systemW/archive/43c48949789cc5a132e0ce67f3378e7cce4b8cc5.tar.gz";
    hash = "sha256-zyfjEQUIwluY3s6EuzDGtu8TAStSxbsvWGyn0iXF4D4=";
  },
  lockFile ? ./Cargo.lock,
}:
let
  package = rustPlatform.buildRustPackage {
    pname = "systemw";
    version = "0.1.0";
    inherit src;
    cargoLock = { inherit lockFile; };
    doCheck = true;
    meta = {
      description = "Services of a Windows PC, declared in Nix";
      group = "Programs";
      homepage = "https://github.com/Novavero-AI/systemW";
      mainProgram = "novaos-rebuild";
    };
  };

  moduleSystem = import ../../../../lib/module-system.nix;

  # The generation of a configuration, which is a module: a set, a function or a
  # file.
  system =
    configuration:
    let
      evaluated = moduleSystem.evalModules {
        modules = [
          ./nix/services.nix
          ./nix/openssh.nix
          ./nix/nova-nix.nix
          { systemw.package = moduleSystem.mkDefault package; }
          configuration
        ];
        specialArgs = { inherit pkgs; };
      };
    in
    stdenv.mkDerivation {
      name = "systemw-generation";
      dontUnpack = true;
      manifest = builtins.toJSON evaluated.config.system.manifest;
      passAsFile = [ "manifest" ];
      # nova-nix writes the store's directory into a derivation's text with the
      # backslashes of Windows, which JSON takes for escapes.
      installPhase = ''
        forward=''${out//\\//}
        forward=''${forward%/*}
        backward=''${forward//\//\\}
        text=$(<"$manifestPath")
        mkdir -p "$out"
        printf '%s\n' "''${text//"$backward"/$forward}" > "$out/manifest.json"
      '';
      passthru = { inherit (evaluated) config options; };
    };
in
package // { inherit system; }
