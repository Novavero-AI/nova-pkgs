# A runner for the Nix tests, after nixpkgs' lib.debug.runTests: it takes
# a set of tests, each { expr; expected; }, and is the list of the tests whose
# expr is not its expected, each as { name; expected; result; }.  A test file
# that evaluates to [ ] passes:
#
#   nova-nix eval --strict tests/eval/fetchurl.nix
#
# A test sees an error only as far as builtins.tryEval does, which drops the
# message; the messages are checked by tests/messages.sh.
tests:
builtins.concatLists (
  builtins.attrValues (
    builtins.mapAttrs (
      name: test:
      if test.expr == test.expected then
        [ ]
      else
        [
          {
            inherit name;
            expected = test.expected;
            result = test.expr;
          }
        ]
    ) tests
  )
)
