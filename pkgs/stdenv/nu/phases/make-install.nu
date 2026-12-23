use make-build.nu
# The install phase with GNU make.  configure has written the output into a makefile it
# made; any other is told by a flag, as prefix=$(out), since make reads the
# output's path from the environment as out.
export def phase [
  --flags: list<string> = []
  --targets: list<string> = [install]
  --makefile: string
] {
  make-build phase --flags $flags --targets $targets --makefile $makefile --serial
}
