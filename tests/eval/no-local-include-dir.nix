# The patch gcc-native-x86_64 applies: it undefines LOCAL_INCLUDE_DIR in
# gcc/cppdefault.cc, which takes /usr/local/include out of the compiler's
# search, and changes nothing else.
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;

  patchLines = text.lines (builtins.readFile ../../pkgs/by-name/gc/gcc-native-x86_64/no-local-include-dir.patch);

  # The part of each line after the prefix.
  after =
    prefix:
    builtins.concatMap (
      line:
      if text.hasPrefix prefix line then
        [ (builtins.substring (builtins.stringLength prefix) (-1) line) ]
      else
        [ ]
    ) patchLines;

  # The lines the patch adds or removes, which are those that begin with the
  # prefix and are not the header of a file.
  changed = prefix: header: builtins.filter (rest: !(text.hasPrefix header rest)) (after prefix);
in
runTests {
  "no-local-include-dir.patch undefines LOCAL_INCLUDE_DIR in gcc/cppdefault.cc, and changes nothing else" = {
    expr = [
      (after "+++ ")
      (changed "+" "++ ")
      (changed "-" "-- ")
    ];
    expected = [
      [ "b/gcc/cppdefault.cc" ]
      [
        "#undef LOCAL_INCLUDE_DIR"
        ""
      ]
      [ ]
    ];
  };
}
