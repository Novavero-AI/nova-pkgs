# lib.escapeShellArg: a string as one word of a POSIX shell command, in
# single quotes, which the shell reads as the string and nothing else.  Only
# the single quote ends a quoted string, so it is the one character that is
# closed, written escaped and reopened.
let
  runTests = import ../lib/run-tests.nix;
  lib = import ../../lib;
in
runTests {
  "a plain word is quoted" = {
    expr = lib.escapeShellArg "src/read.c";
    expected = "'src/read.c'";
  };

  "white space, double quotes, a dollar sign and a backslash stay as they are" = {
    expr = lib.escapeShellArg "a \"b\" $c \\d";
    expected = "'a \"b\" $c \\d'";
  };

  "a single quote is closed, written escaped and reopened" = {
    expr = lib.escapeShellArg "it's";
    expected = "'it'\\''s'";
  };

  "the empty string is a quoted word" = {
    expr = lib.escapeShellArg "";
    expected = "''";
  };
}
