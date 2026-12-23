use make-build.nu
# The dist phase with GNU make: packs the source, and puts the archives into
# tarballs of the output.
export def phase [
  --flags: list<string> = []
  --target: string = "dist"
  --makefile: string
  --tarballs: list<string> = ["*.tar.gz"]
] {
  make-build phase --flags $flags --targets [$target] --makefile $makefile
  let made = $tarballs | each {|pattern| glob $pattern } | flatten
  if ($made | is-empty) {
    error make --unspanned { msg: $"dist: make ($target) made no ($tarballs | str join ' or ')" }
  }
  mkdir ($env.out)/tarballs
  for file in $made { cp $file ($env.out)/tarballs }
}
