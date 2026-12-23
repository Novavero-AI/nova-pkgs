use make-build.nu
# The installCheck phase with GNU make: the makefile's tests of what it installed.
export def phase [
  --flags: list<string> = []
  --target: string = "installcheck"
  --makefile: string
  --serial
] {
  make-build phase --flags $flags --targets [$target] --makefile $makefile --serial=$serial
}
