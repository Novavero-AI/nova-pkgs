use make-build.nu
# The check phase with GNU make: runs the makefile's tests, the target check, or
# test where it has none.  A makefile with neither stops the build, so tests that
# are not there are not taken for tests that passed.
export def phase [
  --flags: list<string> = []
  --target: string
  --makefile: string
  --serial
] {
  let target = $target | default { make-build first-target [check test] $flags $makefile }
  if $target == null {
    error make --unspanned {
      msg: "check: the makefile has no target check or test"
      help: "name it in checkPhase.target, or leave out doCheck"
    }
  }
  make-build phase --flags $flags --targets [$target] --makefile $makefile --serial=$serial
}
