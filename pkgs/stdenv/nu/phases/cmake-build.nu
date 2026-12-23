# The build phase with CMake: builds with the generator's own tool, one job a
# core.
export def phase [
  --flags: list<string> = []      # cmake --build's, and after -- the tool's
  --targets: list<string> = []    # the default target when empty
] {
  let targets = $targets | each {|target| [--target $target] } | flatten
  ^cmake --build . --parallel $env.build.cores ...$targets ...$flags
}
