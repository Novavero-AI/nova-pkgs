let
  pkgs = import <nova-pkgs> { };
in
pkgs.pc {
  packages = [ pkgs.ninja ];

  theme.dark = true;
  explorer.showFileExtensions = true;

  files.".gitconfig".text = ''
    [init]
      defaultBranch = main
    [pull]
      rebase = true
  '';

  environment.variables.EDITOR = "notepad";
}
