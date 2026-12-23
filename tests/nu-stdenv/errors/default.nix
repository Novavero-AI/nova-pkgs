# Builds that fail in a phase's own code, for the place tools/nu-stdenv-build gives
# in this file.  The line at fault ends in the comment "at fault: <package>".
let
  pkgs = import ../../.. { };
  inherit (pkgs) nuStdenv;
  package =
    name: attrs:
    nuStdenv.mkDerivation (
      {
        inherit name;
        src = ../interop/program;
      }
      // attrs
    );
in
rec {
  # Found when the line runs.
  running = package "running" {
    buildPhase = ''
      print "running, first line"
      cp nowhere # at fault: running
    '';
  };

  # Found when Nushell parses the driver, with a line before it that Nix changes.
  parsing = package "parsing" {
    buildPhase = ''
      print "built with ${pkgs.nushell-minimal.name}"
      print "parsing, second line"
      let count: int = "four" # at fault: parsing
      print $count
    '';
  };

  # A program that fails, in the code of an attribute that an override gives.
  attribute = (package "attribute" { buildPhase = ""; }).overrideAttrs {
    postBuild = ''
      print "attribute, first line"
      ^$env.build.toolchain.cc nowhere.c # at fault: attribute
    '';
  };

  # The package that fails is an input of the one that is built.
  dependency = package "dependency" {
    buildInputs = [ running ];
    installPhase = "mkdir $env.out";
  };

  # A setting of the wrong type, which nuStdenv's own code gives the phase.
  setting = package "setting" {
    configurePhase.flags = "-DFOO=ON"; # at fault: setting
  };

  # The same code twice in one file, in lists of phases, whose code has no
  # position and is looked for.
  twice = package "twice" {
    preBuildPhases = [
      (nuStdenv.phase "extra" ''
        cp twice-nowhere # at fault: twice
      '')
    ];
  };
  again = package "again" {
    preBuildPhases = [
      (nuStdenv.phase "extra" ''
        cp twice-nowhere # at fault: twice
      '')
    ];
  };

  # Found by nuStdenv's own check, before a phase runs.
  literal = package "literal" {
    installPhase = ''
      print "literal, first line"
      mkdir "$env.out/bin" # at fault: literal
    '';
  };

  # A variable that no phase before defines.
  variable = package "variable" {
    preBuild = ''
      let version = "1"
    '';
    postInstall = ''
      print $verison # at fault: variable
    '';
  };
}
