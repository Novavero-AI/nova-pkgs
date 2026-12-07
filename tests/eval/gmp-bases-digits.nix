# The patch to gmp's table generator that gcc-core applies: it writes the
# table from fixed digits, log 2 / log base for each base from 2 to 256, in
# place of the build machine's log, so that the table does not depend on the
# machine, and changes nothing else.  That each base's digits are its value
# is checked by tests/gmp-bases-digits.sh, which has a log.
let
  runTests = import ../lib/run-tests.nix;
  text = import ../lib/text.nix;

  patchLines = text.lines (builtins.readFile ../../pkgs/by-name/gc/gcc-core/gmp-bases-digits.patch);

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

  # The digit strings among the lines the patch adds, each a quoted value to
  # sixteen places.
  digits = builtins.filter (quoted: builtins.match "[01][.][0-9]{16}" quoted != null) (
    builtins.concatMap (text.betweenPairs "\"") (changed "+" "++ ")
  );

  # The bases gmp's table holds a value for.
  tableBases = builtins.genList (index: index + 2) 255;
in
runTests {
  "gmp's patch has gmp's base table written from fixed digits, log 2 / log base for each base from 2 to 256, in place of gmp's log, and changes nothing else" = {
    expr = [
      (after "+++ ")
      (changed "-" "-- ")
      (builtins.length digits)
    ];
    expected = [
      [ "b/gen-bases.c" ]
      # The lines gmp's patch takes out of its table generator: the math
      # header, the double that holds each base's value, the value's
      # computation with the build machine's log, and the two formats that
      # print the double.
      [
        "#include <math.h>"
        ""
        "double chars_per_bit_exactly;"
        "  chars_per_bit_exactly = 0.69314718055994530942 / log ((double) base);"
        "          printf (\"%u, %.16f, 0x%x },\\n\","
        "          printf (\"%u, %.16f, CNST_LIMB(0x\","
      ]
      (builtins.length tableBases)
    ];
  };
}
