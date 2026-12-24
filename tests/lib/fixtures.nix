# The names of the checks the ladder's CI jobs build: each tests/ladder/<name>.nix
# is a set of derivations.  check.nix is not one of them but the function the
# others call, and rust-git.nix is left out, since evaluating it fetches git
# repositories and the tests that read these names use no network.
let
  entries = builtins.attrNames (builtins.readDir ../ladder);
  nixFiles = builtins.filter (name: builtins.match ".*\\.nix" name != null) entries;
  names = map (name: builtins.substring 0 (builtins.stringLength name - 4) name) nixFiles;
in
builtins.filter (name: name != "check" && name != "rust-git") names
